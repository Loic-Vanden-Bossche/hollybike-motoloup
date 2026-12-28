import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../auth/services/auth_persistence.dart';
import '../../auth/types/auth_session.dart';
import '../../shared/http/dio_client.dart';
import '../../shared/http/auth_interceptor.dart';
import '../inbox.dart';
import 'app_notifications.dart';
import 'push_card.dart';
import 'notification_nav_intent.dart';

class RealtimeNotificationsFacade {
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  final AuthPersistence _authPersistence = AuthPersistence();

  StreamSubscription<RemoteMessage>? _onMessageSubscription;
  StreamSubscription<RemoteMessage>? _onMessageOpenedAppSubscription;
  StreamSubscription<String>? _onRegisteredSubscription;
  AuthSession? _activeSession;
  Timer? _retry;
  String? _lastTap;
  int _tapSequence = 0;
  String? _presentationId;
  int _revision = 0;
  Future<void> _registration = Future.value();
  bool _cloud = false;
  bool _reconciling = false;
  bool _registrationFailed = false;
  final registered = ValueNotifier<SessionKey?>(null);

  Future<bool> connectNotifications(AuthSession session) async {
    if (_activeSession != null) {
      await disconnect(signOut: _activeSession!.key != session.key);
    }
    _activeSession = session;
    // Saved journeys have local actions even on servers without Firebase.
    await AppNotifications.init(onTap: _handleTap);
    _presentationId = await AppNotifications.activate(session.key);
    final local = await AppNotifications.launchTap();
    if (local != null) await _handleTap(local);
    // Only the authenticated server can confirm that push delivery is enabled.
    // In particular a timeout must never opt a self-hosted club into Firebase.
    _cloud = (await _inbox(session).page(summary: true)).push;
    if (!_cloud || !await _current(session)) return false;
    _onMessageSubscription = FirebaseMessaging.onMessage.listen(
      (message) => _receive(message.data),
    );
    _onMessageOpenedAppSubscription = FirebaseMessaging.onMessageOpenedApp
        .listen((message) => _handleTap(PushTap.parse(message.data)));
    final initial = await _messaging.getInitialMessage();
    if (initial != null) await _handleTap(PushTap.parse(initial.data));

    return reconcilePermission(initial: true);
  }

  /// Called serially by NotificationBloc. Permission changes must not detach
  /// local ride actions or replay the launch intent.
  Future<bool> reconcilePermission({bool initial = false}) async {
    final session = _activeSession;
    if (!_cloud || session == null || !await _current(session)) return false;
    if (!await Permission.notification.isGranted) {
      if (initial || _onRegisteredSubscription != null) {
        registered.value = null;
        _revision++;
        _retry?.cancel();
        await _onRegisteredSubscription?.cancel();
        _onRegisteredSubscription = null;
        await _registration;
        await _unregisterToken(session);
      }
      return false;
    }
    if (_onRegisteredSubscription != null) {
      if (!_registrationFailed) return true;
      await _onRegisteredSubscription?.cancel();
      _onRegisteredSubscription = null;
    }
    _registrationFailed = false;
    _presentationId ??= await AppNotifications.activate(session.key);
    // onRegistered provides an installation ID, not a legacy FCM token.
    if (_presentationId == null) return false;
    unawaited(reconcileRecaps());
    _onRegisteredSubscription = _messaging.onRegistered.listen((token) {
      final current = _activeSession;
      if (current == null || !identical(current, session)) return;
      _retry?.cancel();
      _queueRegistration(current, token, ++_revision, 0);
    });
    try {
      await _messaging.register().timeout(const Duration(seconds: 10));
      return true;
    } catch (_) {
      _revision++;
      _retry?.cancel();
      await _onRegisteredSubscription?.cancel();
      _onRegisteredSubscription = null;
      rethrow;
    }
  }

  Future<void> _receive(InboxJson data) async {
    final session = _activeSession;
    final tap = PushTap.parse(data);
    if (session == null ||
        tap == null ||
        !alertCategories.containsKey(data['category'])) {
      return;
    }
    try {
      if (!await Permission.notification.isGranted) return;
      await _inbox(session).change('verify', id: tap.id, receipt: tap.receipt);
      if (!await _current(session)) return;
      InboxApi.changed.value++;
      await AppNotifications.show(data, verified: session.key);
      if (data['category'] == 'recap') await reconcileRecaps();
    } catch (_) {
      // The inbox stays available when local notifications are disabled.
    }
  }

  Future<bool> _current(AuthSession session) async =>
      (await _authPersistence.currentSession)?.key == session.key &&
      identical(_activeSession, session);

  InboxApi _inbox(AuthSession session) => InboxApi(
    DioClient(authPersistence: _authPersistence).dio
      ..options.connectTimeout = const Duration(seconds: 6),
    session.key,
  );

  /// Older or discreet payloads have no event ID. The authenticated inbox
  /// supplies the association without marking the notification as read.
  Future<void> reconcileRecaps() async {
    final session = _activeSession;
    if (session == null || !_cloud || _reconciling) return;
    _reconciling = true;
    try {
      final pending = await AppNotifications.pendingRecaps(session.key);
      if (pending.isEmpty || !await _current(session)) return;
      final inbox = _inbox(session);
      int? before;
      do {
        final page = await inbox.page(before: before);
        if (!await _current(session)) return;
        for (final entry in page.items) {
          final receipt = pending.remove(entry.id);
          if (receipt == null) continue;
          final event = entry.event;
          if (entry.seen || entry.category != 'recap' || event == null) {
            await AppNotifications.syncInbox(session.key, 'read', id: entry.id);
            continue;
          }
          await inbox.change('verify', id: entry.id, receipt: receipt);
          if (!await _current(session)) return;
          await AppNotifications.show(
            {
              'notification_id': entry.id,
              'receipt': receipt,
              'category': 'recap',
              'discreet': true,
            },
            verified: session.key,
            resolvedEvent: event,
          );
        }
        before = page.next;
      } while (before != null && pending.keys.any((id) => id < before!));
    } catch (_) {
      // Offline: keep the original receipt until next resume or expiry.
    } finally {
      _reconciling = false;
    }
  }

  Future<void> _handleTap(NoticeTap? tap) async {
    final session = _activeSession;
    if (session == null) return;
    if (tap is SavedTap) {
      if (!tap.paused && _lastTap == tap.payload) return;
      final sequence = ++_tapSequence;
      _lastTap = tap.payload;
      try {
        final destination = await AppNotifications.resolveSaved(
          session.key,
          tap,
        );
        if (destination != null &&
            await _current(session) &&
            sequence == _tapSequence) {
          NotificationNavIntent.openSaved(destination);
        }
      } catch (_) {
        if (_lastTap == tap.payload) _lastTap = null;
      }
      return;
    }
    if (tap is PushTap && _lastTap == tap.receipt) return;
    final sequence = ++_tapSequence;
    if (tap is! PushTap) {
      NotificationNavIntent.push(null);
      return;
    }
    _lastTap = tap.receipt;
    int? event;
    try {
      event = await _inbox(session)
          .change('verify', id: tap.id, receipt: tap.receipt);
    } catch (_) {
      if (_lastTap == tap.receipt) _lastTap = null;
    }
    if (await _current(session) && sequence == _tapSequence) {
      // Legacy servers verify the receipt but return no event. Open the inbox
      // rather than marking an unseen offer read before we can display it.
      NotificationNavIntent.push(
        event,
        target: tap.target,
        opening: NoticeOpen(session.key, () async {
          try {
            if (!await _current(session)) return;
            await _inbox(session)
                .change('open', id: tap.id, receipt: tap.receipt);
          } catch (_) {
            // A failed receipt leaves the entry unread for the next inbox sync.
          }
        }),
      );
      _lastTap = null;
    }
  }

  Future<void> disconnect({bool signOut = true}) async {
    final activeSession = _activeSession;
    final cloud = _cloud;
    _cloud = false;
    _activeSession = null;
    registered.value = null;
    _tapSequence++;
    _lastTap = null;
    _presentationId = null;
    _revision++;
    _retry?.cancel();

    await _onMessageSubscription?.cancel();
    _onMessageSubscription = null;
    await _onMessageOpenedAppSubscription?.cancel();
    _onMessageOpenedAppSubscription = null;
    await _onRegisteredSubscription?.cancel();
    _onRegisteredSubscription = null;

    await AppNotifications.detach(
      signOut: signOut,
      session: activeSession?.key,
    );
    await _registration;
    if (signOut && cloud && activeSession != null) {
      await _unregisterToken(activeSession);
    }
  }

  // A slow registration for the previous account must finish before the next
  // account can claim this phone or replace its token.
  void _queueRegistration(
    AuthSession session,
    String token,
    int revision,
    int attempt,
  ) {
    _registration = _registration
        .then((_) async {
          if (_revision != revision || !await _current(session)) return;
          await _registerToken(session, token, revision, attempt);
        })
        .catchError((Object _) {});
  }

  Future<void> _registerToken(
    AuthSession session,
    String token,
    int revision,
    int attempt,
  ) async {
    if (session.deviceId.trim().isEmpty || token.trim().isEmpty) {
      return;
    }

    final ok = await _authorizedRequest(
      session: session,
      method: 'POST',
      path: '/api/notifications/tokens',
      data: {
        'device_id': session.deviceId,
        'platform': 'android',
        'token': token,
        'presentation_id': ?_presentationId,
        'host': session.host,
      },
    );
    if (_revision == revision && identical(_activeSession, session)) {
      registered.value = ok ? session.key : null;
      _registrationFailed = !ok && attempt >= 5;
    }
    if (!ok &&
        attempt < 5 &&
        _revision == revision &&
        await _current(session)) {
      _retry = Timer(Duration(seconds: 10 << attempt), () {
        if (_revision == revision) {
          _queueRegistration(session, token, revision, attempt + 1);
        }
      });
    }
  }

  Future<void> _unregisterToken(AuthSession session) async {
    if (session.deviceId.trim().isEmpty) {
      return;
    }

    await _authorizedRequest(
      session: session,
      method: 'DELETE',
      path: '/api/notifications/tokens',
      data: {
        'device_id': session.deviceId,
        'platform': 'android',
        'host': session.host,
      },
    );
  }

  Future<bool> _authorizedRequest({
    required AuthSession session,
    required String method,
    required String path,
    Map<String, dynamic>? data,
  }) async {
    try {
      final client = DioClient(
        host: session.host,
        authPersistence: _authPersistence,
      ).dio;
      client.options.connectTimeout = const Duration(seconds: 6);
      await client.request(
        path,
        data: data,
        options: Options(
          method: method,
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 8),
          extra: {AuthInterceptor.sessionKey: session.key},
          contentType: Headers.jsonContentType,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
