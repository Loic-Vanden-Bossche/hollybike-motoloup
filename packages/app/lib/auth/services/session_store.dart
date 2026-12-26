import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A repeated secure read failed and Android found unusable key material.
class UnreadableSession implements Exception {
  const UnreadableSession();
}

/// The UI and Android tracking service run in separate Flutter engines.
/// Only hold the lock for local read/modify/write, never during a network call.
class SessionStore {
  static const _key = 'sessions-store';
  static const _channel = MethodChannel('com.hollybike/session_store');
  static Future<void> _tail = Future.value();
  final FlutterSecureStorage storage;
  bool signedOut = false;

  SessionStore({
    this.storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(resetOnError: false, migrateWithBackup: true),
    ),
  });

  Future<T> _locked<T>(FutureOr<T> Function() action) {
    final result = _tail.then((_) async {
      if (Platform.isAndroid) await _channel.invokeMethod<void>('acquire');
      try {
        return await action();
      } finally {
        if (Platform.isAndroid) await _channel.invokeMethod<void>('release');
      }
    });
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<T> transaction<T>(FutureOr<T> Function(List<AuthSession>) action) =>
      _locked(() async => action(await _decode(await _readSecure())));

  Future<String?> _readSecure() => _retry(() => storage.read(key: _key));

  /// Only the foreground sign-in screen can request recovery. Recheck under
  /// the same lock as the tracking engine in case the session is readable now.
  Future<AuthSession?> restore({bool reconnect = false}) => _locked(() async {
    final String? raw;
    try {
      raw = await _readSecure();
    } on PlatformException catch (error) {
      if (!await _hasBrokenKey(error)) rethrow;
      if (!reconnect) throw const UnreadableSession();
      await _startSignedOut();
      return null;
    }
    final all = await _decode(raw);
    return signedOut ? null : all.firstOrNull;
  });

  Future<bool> _hasBrokenKey(PlatformException error) async {
    if (Platform.isAndroid &&
        await _channel.invokeMethod<bool>('canRecover') != true) {
      return false;
    }
    final report = await storage.checkUpgradeStatus();
    if (report.state == SecureStorageUpgradeState.legacyDataUnreadable &&
        (report.reason == SecureStorageUpgradeReason.missingKeyMaterial ||
            report.reason == SecureStorageUpgradeReason.decryptFailed)) {
      return true;
    }
    // A backup may contain just the wrapped key, or no algorithm markers.
    // In that case the inspector cannot test a sample. Only accept explicit
    // key mismatch errors from flutter_secure_storage, never a generic failure.
    if (report.reason != SecureStorageUpgradeReason.missingAlgorithmMarkers &&
        !(report.state == SecureStorageUpgradeState.ok &&
            report.entryCount == 0)) {
      return false;
    }
    final message = error.message ?? '';
    return message.contains('Failed to unwrap key') ||
        message.contains('Migration failed after algorithm change') ||
        (error.details is String &&
            (error.details as String).contains('AEADBadTagException'));
  }

  Future<void> _startSignedOut() async {
    // Android initializes the cipher even for containsKey. A separate prefix
    // shares the wrapped key but isolates the plugin's cached resetOnError
    // setting from all future reads and writes of the real session.
    await storage.containsKey(
      key: _key,
      aOptions: const AndroidOptions(
        preferencesKeyPrefix: 'hollybike_recovery',
        resetOnError: true,
        migrateOnAlgorithmChange: false,
      ),
    );
    const empty = '[]';
    await storage.write(key: _key, value: empty);
    if (await _readSecure() != empty) {
      throw StateError('Session recovery could not be verified');
    }
    final legacy = await SharedPreferences.getInstance();
    await legacy.remove(_key);
    signedOut = false;
  }

  Future<T> _retry<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } on PlatformException {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      return operation();
    }
  }

  Future<List<AuthSession>> _decode(String? raw) async {
    SharedPreferences? legacy;
    Iterable<dynamic> entries;
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        entries = decoded is List ? decoded : const [];
      } on FormatException {
        // Leave the unreadable value untouched until a successful sign-in.
        entries = const [];
      }
    } else {
      legacy = await SharedPreferences.getInstance();
      final saved = legacy.get(_key);
      entries = saved is List ? saved : const [];
    }
    final first = entries.firstOrNull;
    signedOut = first is Map && first['inactive'] == true;
    final sessions = <AuthSession>[];
    for (final entry in entries) {
      try {
        final session = AuthSession.fromJson(
          entry is String ? entry : jsonEncode(entry),
        );
        if (session.deviceId.isEmpty ||
            session.refreshToken.isEmpty ||
            session.host.isEmpty ||
            session.token.isEmpty) {
          throw const FormatException('Session incomplète');
        }
        sessions.add(session);
      } on FormatException {
        if (sessions.isEmpty) signedOut = true;
      } on TypeError {
        if (sessions.isEmpty) signedOut = true;
      }
    }
    if (legacy != null && sessions.isNotEmpty) {
      await save(sessions);
      await legacy.remove(_key);
    }
    return sessions;
  }

  Future<void> save(List<AuthSession> sessions, {bool? inactive}) async {
    final records = sessions.map((s) => s.asMap()).toList();
    // Revoking the selected account must not silently activate a second account on restart.
    if ((inactive ?? signedOut) && records.isNotEmpty) {
      records.first['inactive'] = true;
    }
    final value = jsonEncode(records);
    await _retry(() => storage.write(key: _key, value: value));
  }
}
