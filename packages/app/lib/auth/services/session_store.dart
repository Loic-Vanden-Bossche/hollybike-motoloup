import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  Future<T> transaction<T>(FutureOr<T> Function(List<AuthSession>) action) {
    final result = _tail.then((_) async {
      if (Platform.isAndroid) await _channel.invokeMethod<void>('acquire');
      try {
        return await action(await _read());
      } finally {
        if (Platform.isAndroid) await _channel.invokeMethod<void>('release');
      }
    });
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<T> _retry<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } on PlatformException {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      return operation();
    }
  }

  Future<List<AuthSession>> _read() async {
    final raw = await _retry(() => storage.read(key: _key));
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
      entries = legacy.getStringList(_key) ?? const [];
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
