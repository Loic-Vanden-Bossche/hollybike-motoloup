import 'dart:ui' show Brightness;

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/association/club_appearance_cache.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/notification/background/notice_badge.dart';
import 'package:hollybike/notification/background/notice_ledger.dart';
import 'package:hollybike/notification/background/push_card.dart';
import 'package:hollybike/notification/background/push_profile.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

class _Store extends Fake implements SharedPreferencesAsync {
  _Store({this.unavailable = false});
  final values = <String, String>{};
  final bool unavailable;
  @override
  Future<String?> getString(String key) async {
    if (unavailable) throw StateError('unavailable');
    return values[key];
  }

  @override
  Future<void> setString(String key, String value) async {
    if (unavailable) throw StateError('unavailable');
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const account = (host: 'local', deviceId: 'one', email: 'a@example.invalid');
  const other = (host: 'other', deviceId: 'one', email: 'a@example.invalid');
  final scope = PushProfile.localScope(account);
  final club = Association.fromJsonObject({
    'id': 2,
    'name': 'Forêt',
    'status': 'Enabled',
    'brand': {
      'day': {'accent': '#471235', 'action': '#682351'},
    },
  });
  const data = {
    'notification_id': '42',
    'receipt': 'test',
    'category': 'recap',
  };
  final now = DateTime(2026, 12, 25);
  test(
    'Les seuls tons persistés suivent le compte et le retrait du thème',
    () async {
      final prefs = _Store();
      final cache = ClubAppearanceCache(null, noticeStorage: prefs);
      await cache.save(account, club);
      expect(
        prefs.values.values.single,
        matches(RegExp(r'^(ff[0-9a-f]{6}){6}$')),
      );
      expect(
        await NoticeBadge.load(
          PushProfile.localScope(other),
          'hour',
          storage: prefs,
        ),
        isNull,
      );
      for (final kind in [...alertCategories.keys, 'offer']) {
        final mode = kind == 'hour' ? Brightness.dark : Brightness.light;
        final scheme = HollyTheme.forClub(mode, club).colorScheme;
        final art = (await NoticeBadge.load(
          scope,
          kind,
          storage: prefs,
          brightness: mode,
        ))!;
        final icon = img.decodePng(art.icon.data)!;
        expect((icon.width, icon.height), (204, 198));
        expect(icon.getPixel(0, 0).a, 0);
        final expected = art.color.toARGB32() & 0xffffff;
        expect(
          icon.any(
            (p) => p.a == 255 && (p.r * 65536 + p.g * 256 + p.b) == expected,
          ),
          isTrue,
        );
        expect(
          art.color.toARGB32(),
          (const {'hour', 'offer', 'weather'}.contains(kind)
                  ? scheme.copper
                  : scheme.secondary)
              .toARGB32(),
        );
      }
      await cache.save(
        account,
        Association.fromJsonObject({
          'id': 2,
          'name': 'Forêt',
          'status': 'Enabled',
        }),
      );
      expect(prefs.values, isEmpty);
      await cache.save(account, club);
      await cache.save(account, null);
      expect(prefs.values, isEmpty);
    },
  );

  test(
    'Une panne du cache des couleurs ne coupe ni la carte ni le profil',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = _Store(unavailable: true);
      final cache = ClubAppearanceCache(
        await SharedPreferences.getInstance(),
        noticeStorage: prefs,
      );
      await cache.save(account, club);
      expect(cache.read(account)?.day, club.day);
      final art = await NoticeBadge.load(scope, 'recap', storage: prefs);
      expect(art, isNull);
      final normal = PushCard.from(data, now: now, artwork: art)!;
      expect(normal.android.largeIcon!.data, 'hb_notice_recap');
    },
  );

  test(
    'Les cartes discrètes et les bilans masqués restent génériques',
    () async {
      final prefs = _Store();
      await ClubAppearanceCache(null, noticeStorage: prefs).save(account, club);
      final art = (await NoticeBadge.load(scope, 'recap', storage: prefs))!;
      final card = PushCard.from(data, now: now, artwork: art)!;
      expect(card.android.largeIcon, same(art.icon));
      final hidden = PushCard.from(
        {...data, 'discreet': 'true'},
        now: now,
        artwork: art,
      )!;
      expect(hidden.android.largeIcon!.data, 'hb_notice_private');
      expect(hidden.android.actions, isEmpty);
      expect(hidden.android.color, isNot(art.color));
      final slot = NoticeLedger(scope, now).slot(event: 7)..discreet = true;
      final summary = SummaryCard.prepare(
        slot,
        active: const [],
        discreet: false,
        remote: card,
        artwork: art,
      )!;
      expect(summary.android.largeIcon!.data, 'hb_notice_private');
      expect(summary.android.actions, isEmpty);
      final normal = SummaryCard.prepare(
        NoticeLedger(scope, now).slot(event: 8),
        active: const [],
        discreet: false,
        remote: card,
        artwork: art,
      )!;
      expect(normal.android.largeIcon, same(art.icon));
      expect(await NoticeBadge.load(scope, 'private', storage: prefs), isNull);
      expect(await NoticeBadge.load(scope, '../club', storage: prefs), isNull);
      prefs.values.updateAll((key, value) => 'invalid');
      expect(await NoticeBadge.load(scope, 'club', storage: prefs), isNull);
    },
  );
}
