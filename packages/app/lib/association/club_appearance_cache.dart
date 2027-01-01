import 'dart:convert';
import 'dart:ui' show Brightness;

import 'package:crypto/crypto.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notification/background/notice_badge.dart';
import '../notification/background/push_profile.dart';
import '../theme/holly_theme.dart';
import 'types/association.dart';

/// Only used for a restored account until its profile loads. Do not persist
/// signed image URLs, contact details or the meeting location in preferences.
class ClubAppearanceCache {
  const ClubAppearanceCache(this._preferences, {this.noticeStorage});
  final SharedPreferences? _preferences;
  final SharedPreferencesAsync? noticeStorage;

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
    await Future.wait([_saveProfile(session, club), _saveBadge(session, club)]);
  }

  Future<void> _saveBadge(SessionKey session, Association? club) async {
    try {
      final inks = <int>[];
      if (club != null && (club.day.isNotEmpty || club.night.isNotEmpty)) {
        for (final mode in [Brightness.light, Brightness.dark]) {
          final scheme = HollyTheme.forClub(mode, club).colorScheme;
          if (!scheme.isClub) break;
          inks.addAll([
            scheme.secondary.toARGB32(),
            scheme.copper.toARGB32(),
            scheme.onSecondary.toARGB32(),
          ]);
        }
      }
      await NoticeBadge.save(
        PushProfile.localScope(session),
        inks.length == 6 ? inks : null,
        storage: noticeStorage,
      );
    } catch (_) {
      // The offline appearance cache remains independent of push support.
    }
  }

  Future<void> _saveProfile(SessionKey session, Association? club) async {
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
