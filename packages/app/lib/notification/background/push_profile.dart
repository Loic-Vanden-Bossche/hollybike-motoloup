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
  final String scope;
  final bool discreet;
  final bool enabled;
  final Set<String> muted;
  final bool quiet;
  final int from, until;
  final String zone;

  const PushProfile._(
    this.id,
    this._account,
    this.scope,
    this.discreet,
    this.enabled,
    this.muted, {
    this.quiet = false,
    this.from = 1320,
    this.until = 480,
    this.zone = 'Europe/Paris',
  });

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
    return PushProfile._(
      id,
      _digest(id, owner),
      localScope(owner),
      false,
      true,
      const {},
    );
  }

  /// A local save can predate FCM registration or run without it. Keep
  /// notification identities stable when the installation binding rotates.
  static String localScope(SessionKey owner) => _digest('local', owner);

  bool quietAt(int minute) =>
      quiet &&
      (from < until
          ? minute >= from && minute < until
          : minute >= from || minute < until);

  bool belongsTo(SessionKey owner) => _account == _digest(id, owner);

  bool accepts(Map<String, dynamic> data) =>
      data['presentation_id'] == id &&
      enabled &&
      !muted.contains(data['category']);

  bool sameSettings(PushProfile other) =>
      enabled == other.enabled &&
      discreet == other.discreet &&
      quiet == other.quiet &&
      from == other.from &&
      until == other.until &&
      zone == other.zone &&
      setEquals(muted, other.muted);

  PushProfile withSettings(Map<String, dynamic> settings) => PushProfile._(
    id,
    _account,
    scope,
    settings['discreet'] == true,
    settings['enabled'] != false,
    Set<String>.from(settings['muted'] ?? const []),
    quiet: settings['quiet'] == true,
    from: settings['from'] ?? 1320,
    until: settings['until'] ?? 480,
    zone: settings['zone'] ?? 'Europe/Paris',
  );

  Future<void> save({SessionKey? verified}) =>
      SharedPreferencesAsync().setString(
        _key,
        jsonEncode({
          'id': id,
          'owner': _account,
          'scope': verified == null ? scope : localScope(verified),
          'discreet': discreet,
          'enabled': enabled,
          'muted': muted.toList(),
          'quiet': quiet,
          'from': from,
          'until': until,
          'zone': zone,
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
        map['scope'] ?? id,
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
