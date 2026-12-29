import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'types/association.dart';

/// Only used for a restored account until its profile loads. Do not persist
/// signed image URLs, contact details or the meeting location in preferences.
class ClubAppearanceCache {
  const ClubAppearanceCache(this._preferences);
  final SharedPreferences? _preferences;

  String _key(SessionKey key) {
    final id = jsonEncode([key.host, key.deviceId, key.email]);
    return 'appearance.club.${sha256.convert(utf8.encode(id))}';
  }

  bool _hasAppearance(Association club) =>
      club.hasEffect ||
      club.day.isNotEmpty ||
      club.night.isNotEmpty ||
      club.membersLabel.isNotEmpty ||
      club.clubLabel.isNotEmpty;

  Association? read(SessionKey? session) {
    if (session == null) return null;
    try {
      final data = _preferences?.getString(_key(session));
      if (data == null) return null;
      final club = Association.fromJsonObject(jsonDecode(data));
      return _hasAppearance(club) ? club : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> save(SessionKey session, Association? club) async {
    final prefs = _preferences;
    if (prefs == null) return;
    final key = _key(session);
    try {
      if (club == null || !_hasAppearance(club)) {
        if (prefs.containsKey(key)) await prefs.remove(key);
        return;
      }
      final data = jsonEncode({
        'id': club.id,
        'name': club.name,
        'status': club.status,
        'brand': {
          'revision': club.revision,
          'clubLabel': club.clubLabel,
          'membersLabel': club.membersLabel,
          'day': club.day,
          'night': club.night,
          'effect': club.effect.name,
          'effectIntensity': club.effectIntensity,
        },
      });
      if (prefs.get(key) != data) await prefs.setString(key, data);
    } catch (_) {
      // Appearance storage must never block sign-in or a profile refresh.
    }
  }
}
