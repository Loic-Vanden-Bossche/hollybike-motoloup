import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/types/auth_session.dart';

/// The Firebase isolate has no UI session or session-store lock. This random
/// delivery id authorizes no API calls. It only identifies the active binding
/// on this installation, including after process death or an account change.
class PushProfile {
  static const _key = 'hollybike.android.push';
  final String id;
  final String _account;
  final bool discreet;
  final bool enabled;
  final Set<String> muted;

  const PushProfile._(
    this.id,
    this._account,
    this.discreet,
    this.enabled,
    this.muted,
  );

  static String _digest(String id, SessionKey owner) => sha256
      .convert(
        utf8.encode(jsonEncode([id, owner.host, owner.deviceId, owner.email])),
      )
      .toString();

  factory PushProfile.create(SessionKey owner) {
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return PushProfile._(id, _digest(id, owner), false, true, const {});
  }

  bool belongsTo(SessionKey owner) => _account == _digest(id, owner);

  bool accepts(Map<String, dynamic> data) =>
      data['presentation_id'] == id &&
      enabled &&
      !muted.contains(data['category']);

  bool sameSettings(PushProfile other) =>
      enabled == other.enabled &&
      discreet == other.discreet &&
      setEquals(muted, other.muted);

  PushProfile withSettings(Map<String, dynamic> settings) => PushProfile._(
    id,
    _account,
    settings['discreet'] == true,
    settings['enabled'] != false,
    Set<String>.from(settings['muted'] ?? const []),
  );

  Future<void> save() => SharedPreferencesAsync().setString(
    _key,
    jsonEncode({
      'id': id,
      'owner': _account,
      'discreet': discreet,
      'enabled': enabled,
      'muted': muted.toList(),
    }),
  );

  static Future<void> clear() => SharedPreferencesAsync().remove(_key);

  // Uncached reads are important across foreground and background engines.
  static Future<PushProfile?> read() async {
    final raw = await SharedPreferencesAsync().getString(_key);
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final id = map['id'] as String;
      if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) return null;
      return PushProfile._(
        id,
        map['owner'],
        false,
        true,
        const {},
      ).withSettings(map);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}
