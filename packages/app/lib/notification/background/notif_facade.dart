import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../auth/services/auth_persistence.dart';
import '../../auth/types/auth_session.dart';
import '../../shared/http/dio_client.dart';
import '../../shared/http/auth_interceptor.dart';
import '../inbox.dart';
import 'app_notifications.dart';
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
  int _revision = 0;
  Future<void> _registration = Future.value();

  Future<bool> connectNotifications(AuthSession session) async {
    if (_activeSession != null) await disconnect();
    if (await _isOnPremiseBackend(session)) return false;
    _activeSession = session;
    await AppNotifications.init(onTapPayload: _onLocalNotificationTapped);
    final local = await AppNotifications.launchPayload();
    if (local != null) await _onLocalNotificationTapped(local);
    _onMessageSubscription = FirebaseMessaging.onMessage.listen(
      (message) => _receive(message.data),
    );
    _onMessageOpenedAppSubscription = FirebaseMessaging.onMessageOpenedApp
        .listen((message) => _handleTap(message.data));
    final initial = await _messaging.getInitialMessage();
    if (initial != null) await _handleTap(initial.data);

    // Permission is requested from the alerts screen only after an explicit tap.
    if (!await Permission.notification.isGranted) {
      await _unregisterToken(session);
      return false;
    }
    _onRegisteredSubscription = _messaging.onRegistered.listen((token) {
      final current = _activeSession;
      if (current == null) return;
      _retry?.cancel();
      _queueRegistration(current, token, ++_revision, 0);
    });
    await _messaging.register();
    return true;
  }

  Future<void> _receive(InboxJson data) async {
    final session = _activeSession;
    final id = int.tryParse(data['notification_id'].toString());
    final receipt = data['receipt'];
    final category = data['category'];
    InboxApi.changed.value++;
    if (session == null ||
        id == null ||
        receipt is! String ||
        !alertCategories.containsKey(category)) {
      return;
    }
    try {
      await _inbox(session).change('verify', id: id, receipt: receipt);
      if (!await _current(session)) return;
      await AppNotifications.showOneShot(
        id: id,
        category: category,
        title: data['title'] ?? 'HollyBike',
        body: data['body'] ?? 'Nouvelle notification',
        payload: jsonEncode({'notification_id': id, 'receipt': receipt}),
      );
    } catch (_) {
      // The inbox stays available when local notifications are disabled.
    }
  }

  Future<bool> _current(AuthSession session) async =>
      (await _authPersistence.currentSession)?.key == session.key &&
      identical(_activeSession, session);

  InboxApi _inbox(AuthSession session) =>
      InboxApi(DioClient(authPersistence: _authPersistence).dio, session.key);

  Future<void> _handleTap(InboxJson data) async {
    final session = _activeSession;
    final id = int.tryParse(data['notification_id'].toString());
    final receipt = data['receipt'];
    if (session == null) return;
    if (id == null || receipt is! String) {
      NotificationNavIntent.push(null);
      return;
    }
    if (_lastTap == receipt) return;
    _lastTap = receipt;
    int? event;
    try {
      event = await _inbox(session).change('open', id: id, receipt: receipt);
    } catch (_) {
      _lastTap = null;
    }
    if (await _current(session)) NotificationNavIntent.push(event);
  }

  Future<void> _onLocalNotificationTapped(String? raw) async {
    if (raw == null || !raw.startsWith('{')) return;
    try {
      final payload = jsonDecode(raw);
      if (payload is InboxJson) await _handleTap(payload);
    } on FormatException {
      return;
    }
  }

  Future<void> disconnect() async {
    final activeSession = _activeSession;
    _activeSession = null;
    _lastTap = null;
    _revision++;
    _retry?.cancel();

    await _onMessageSubscription?.cancel();
    _onMessageSubscription = null;
    await _onMessageOpenedAppSubscription?.cancel();
    _onMessageOpenedAppSubscription = null;
    await _onRegisteredSubscription?.cancel();
    _onRegisteredSubscription = null;

    await _registration;
    if (activeSession != null) {
      await _unregisterToken(activeSession);
    }
  }

  Future<bool> _isOnPremiseBackend(AuthSession session) async {
    try {
      final client = DioClient(host: session.host).dio;
      client.options.connectTimeout = const Duration(seconds: 5);
      client.options.receiveTimeout = const Duration(seconds: 5);
      final response = await client.get('/api/on-premise');
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data['is_on_premise'] == true;
      }
      if (data is Map) {
        return data['is_on_premise'] == true;
      }
      return false;
    } catch (_) {
      return false;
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
        'host': session.host,
      },
    );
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
