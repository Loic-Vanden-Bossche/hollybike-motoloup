import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:hollybike/auth/services/session_store.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/types/expired_session_exception.dart';

class AuthPersistence {
  static final _shared = AuthPersistence.isolated();
  factory AuthPersistence() => _shared;

  final SessionStore _store;
  final Dio _client;
  final bool background;
  final _expired = StreamController<AuthSession>.broadcast();
  final _inFlight = <SessionKey, Future<AuthSession>>{};
  bool _connected = false;

  AuthPersistence.isolated({
    SessionStore? store,
    Dio? client,
    this.background = false,
  }) : _store = store ?? SessionStore(),
       _client =
           client ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 8),
               sendTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 15),
               followRedirects: false,
             ),
           );

  Stream<AuthSession> get currentSessionExpiredStream => _expired.stream;
  Future<List<AuthSession>> get sessions => _store.transaction((all) => all);
  Future<AuthSession?> get currentSession =>
      _store.transaction((all) => _store.signedOut ? null : all.firstOrNull);
  bool get isDisconnected => !_connected;

  Future<AuthSession?> restore({bool reconnect = false}) async {
    final saved = await _store.restore(reconnect: reconnect && !background);
    _connected = saved != null;
    return saved;
  }

  Future<AuthSession?> find(SessionKey key) =>
      _store.transaction((all) => all.where((s) => s.key == key).firstOrNull);

  Future<AuthSession?> getSessionByHostAndDevice(
    String host,
    String deviceId,
  ) => _store.transaction(
    (all) =>
        all.where((s) => s.host == host && s.deviceId == deviceId).singleOrNull,
  );

  Future<void> signIn(AuthSession session) => _store.transaction((all) async {
    all.removeWhere(
      (s) =>
          s.host == session.host &&
          (s.email.isNotEmpty && session.email.isNotEmpty
              ? s.key.email == session.key.email
              : s.deviceId == session.deviceId),
    );
    await _store.save([session, ...all], inactive: false);
    _connected = true;
  });

  // A list tile can outlive a rotation. Move the stored credentials, never the tile's copy.
  Future<AuthSession> select(AuthSession session) =>
      _store.transaction((all) async {
        final index = all.indexWhere((s) => s.key == session.key);
        if (index < 0) throw ExpiredSessionException(session);
        all.insert(0, all.removeAt(index));
        await _store.save(all, inactive: false);
        _connected = true;
        return all.first;
      });

  Future<AuthSession?> removeSession(
    AuthSession session, {
    SessionKey? successor,
    bool quitAll = false,
  }) => _store.transaction((all) async {
    if (_store.signedOut || all.firstOrNull?.key != session.key) {
      throw StateError('Le compte actif a changé.');
    }
    all.removeWhere((s) => quitAll || s.key == session.key);
    if (!quitAll && all.firstOrNull?.key != successor) {
      throw StateError('Les comptes enregistrés ont changé.');
    }
    await _store.save(all);
    _connected = all.isNotEmpty;
    return all.firstOrNull;
  });

  Future<void> refreshIfNeeded() async {
    try {
      final session = await currentSession;
      if (session != null) await fresh(session);
    } catch (_) {
      // Foreground warm-up is best effort. The next request can resume the same rotation.
    }
  }

  Future<AuthSession> fresh(AuthSession session) =>
      session.needsRefresh ? renew(session) : Future.value(session);

  Future<AuthSession> renew(AuthSession sent) {
    return _inFlight.putIfAbsent(
      sent.key,
      () => _renew(sent).whenComplete(() {
        _inFlight.remove(sent.key);
      }),
    );
  }

  Future<AuthSession> _renew(AuthSession sent) async {
    final prepared = await _store.transaction((all) async {
      final index = all.indexWhere((s) => s.key == sent.key);
      if (index < 0) throw ExpiredSessionException(sent);
      final latest = all[index];
      if (latest != sent || latest.requestId != null) return latest;

      // Persist before the PATCH. A killed app or a dropped response must
      // retry the same rotation, including from the tracking engine.
      final rng = Random.secure();
      final id = base64Url
          .encode(List.generate(32, (_) => rng.nextInt(256)))
          .replaceAll('=', '');
      all[index] = latest.pending(id);
      await _store.save(all);
      return all[index];
    });
    if (prepared != sent) return prepared;

    final Response<dynamic> response;
    try {
      response = await _client.patch(
        '${prepared.host}/api/auth/refresh',
        data: {
          'device': prepared.deviceId,
          'token': prepared.refreshToken,
          'requestId': prepared.requestId,
        },
      );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if ((status != 401 && status != 403) ||
          error.response?.data != 'invalid_session') {
        rethrow;
      }
      return _commit(prepared, null);
    }

    final next = AuthSession.fromResponseJson(
      prepared.host,
      prepared.email,
      response.data,
    );
    if (next.deviceId != prepared.deviceId) {
      throw const FormatException('Appareil de renouvellement inattendu');
    }
    return _commit(prepared, next);
  }

  Future<AuthSession> _commit(AuthSession previous, AuthSession? next) =>
      _store.transaction((all) async {
        final index = all.indexWhere((s) => s.key == previous.key);
        if (index < 0) throw ExpiredSessionException(previous);
        // Ignore late responses after another engine rotated, or the user signed out.
        if (all[index] != previous ||
            all[index].requestId != previous.requestId) {
          return all[index];
        }
        if (next == null) {
          if (!background) {
            all.removeAt(index);
            final active = index == 0 && !_store.signedOut;
            await _store.save(all, inactive: active || _store.signedOut);
            if (active) {
              _connected = false;
              _expired.add(previous);
            }
          }
          throw ExpiredSessionException(previous);
        }
        all[index] = next;
        await _store.save(all);
        return next;
      });
}
