import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/association/club_appearance_cache.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/search/widgets/search_directory.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';

const legacy = {'id': 2, 'name': 'Riders des Alpes', 'status': 'Enabled'};
final branded = {
  ...legacy,
  'picture': 'light.png',
  'brand': {
    'images': {
      'darkLogo': 'night.png',
      'cover': 'club.jpg',
      'eventCover': 'ride.jpg',
    },
    'tagline': 'Des lacs aux sommets',
    'day': {'accent': '#4a3971', 'action': '#942321'},
    'night': {'accent': '#ab82fa', 'action': '#fa789c'},
  },
};

void main() {
  loadVisualFonts();
  test('Les effets seuls sont restaurés pour le bon compte', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cache = ClubAppearanceCache(prefs);
    const key = (host: 'local', deviceId: 'one', email: 'a@example.invalid');
    final club = Association.fromJsonObject({
      ...legacy,
      'brand': {'effect': 'lilas', 'effectIntensity': 37},
    });
    await cache.save(key, club);
    final restored = ClubAppearanceCache(prefs).read(key)!;
    expect(restored.effect, ClubEffect.lilas);
    expect(restored.effectIntensity, 37);
    expect(
      cache.read((host: 'other', deviceId: key.deviceId, email: key.email)),
      isNull,
    );
    await cache.save(key, Association.fromJsonObject(legacy));
    expect(cache.read(key), isNull);
  });

  test('Le thème par défaut ne dépend ni du nom ni des effets inconnus', () {
    for (final brand in [
      null,
      {'effect': 'none'},
      {'effect': 'chrome', 'effectIntensity': 0},
      {'effect': 'future-effect'},
    ]) {
      final club = Association.fromJsonObject({
        ...legacy,
        'name': 'Moto-Loup',
        'brand': brand,
      });
      expect(
        HollyTheme.forClub(Brightness.light, club),
        same(HollyTheme.light),
      );
      expect(HollyTheme.forClub(Brightness.dark, club), same(HollyTheme.dark));
    }
  });
  final personalized = Association.fromJsonObject({
    ...legacy,
    'picture': 'big.png',
    'brand': {
      'revision': 42,
      'day': {'accent': '#8d4558', 'action': '#99563f'},
      'night': {'accent': '#bb8f9b', 'action': '#c38e7c'},
      'images': {'compactLogo': 'small.png', 'darkLogo': 'white.png'},
      'meetup': 'Le vendredi au local',
      'clubLabel': 'Le local',
      'membersLabel': 'Les pilotes',
    },
  });
  test(
    'Les surfaces suivent le club et conservent la typographie et les formes',
    () {
      expect(personalized.logo(true), 'white.png');
      expect(personalized.logo(false), 'big.png');
      expect(personalized.logo(true, compact: true), 'small.png');
      expect(personalized.clubLabel, 'Le local');
      expect(personalized.membersLabel, 'Les pilotes');
      for (final mode in Brightness.values) {
        final dark = mode == Brightness.dark;
        final base = dark ? HollyTheme.dark : HollyTheme.light;
        final theme = HollyTheme.forClub(mode, personalized);
        final scheme = theme.colorScheme;
        expect(scheme.copper, Color(dark ? 0xffc38e7c : 0xff99563f));
        expect(scheme.secondary, Color(dark ? 0xffbb8f9b : 0xff8d4558));
        expect(scheme.onCopper, scheme.onSecondary);
        expect(scheme.primary, isNot(base.colorScheme.primary));
        expect(
          scheme.primaryContainer,
          isNot(base.colorScheme.primaryContainer),
        );
        final title = theme.textTheme.titleLarge!;
        final original = base.textTheme.titleLarge!;
        expect(title.color, scheme.onPrimary);
        expect(title.fontFamily, original.fontFamily);
        expect(title.fontSize, original.fontSize);
        expect(title.fontWeight, original.fontWeight);
        expect(theme.filledButtonTheme.style?.backgroundBuilder, isNotNull);
        expect(
          theme.filledButtonTheme.style?.shape?.resolve({}),
          base.filledButtonTheme.style?.shape?.resolve({}),
        );
        expect(
          HollyTheme.forClub(mode, Association.fromJsonObject(legacy)),
          same(base),
        );
      }
    },
  );
  test(
    'Les anciens styles ne rétablissent pas leurs couleurs automatiques',
    () {
      for (final style in ['roadbook', 'modern']) {
        final brand = {
          'style': style,
          'clubLabel': 'Le local',
          'day': {
            'accent': '#101112',
            'action': '#ffda1a',
            'onAction': '#101112',
          },
          'night': {
            'accent': '#ffda1a',
            'action': '#ffda1a',
            'onAction': '#101112',
          },
        };
        final old = Association.fromJsonObject({...legacy, 'brand': brand});
        expect(old.clubLabel, 'Le local');
        expect(
          HollyTheme.forClub(Brightness.light, old),
          same(HollyTheme.light),
        );
        expect(HollyTheme.forClub(Brightness.dark, old), same(HollyTheme.dark));
        final chosen = Association.fromJsonObject({
          ...legacy,
          'brand': {...brand, 'accent': '#101112'},
        });
        expect(chosen.day, {'accent': '#101112'});
      }
    },
  );
  test('Une couleur personnelle brute garde sa teinte dans les deux modes', () {
    final old = Association.fromJsonObject({
      ...legacy,
      'brand': {
        'style': 'modern',
        'action': '#aa6046',
        'day': {'action': '#aa6046', 'onAction': '#101112'},
        'night': {'action': '#aa6046', 'onAction': '#101112'},
      },
    });
    expect(
      HollyTheme.forClub(Brightness.light, old).colorScheme.copper,
      const Color(0xff99563f),
    );
    expect(
      HollyTheme.forClub(Brightness.dark, old).colorScheme.copper,
      const Color(0xffc38e7c),
    );
  });
  test(
    'Le cache hors ligne reste isolé par serveur, compte et appareil',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = ClubAppearanceCache(prefs);
      const key = (
        host: 'first',
        deviceId: 'one',
        email: 'user@example.invalid',
      );
      await cache.save(key, personalized);
      final restored = ClubAppearanceCache(prefs).read(key)!;
      expect(restored.revision, 42);
      expect(restored.day, personalized.day);
      expect(restored.hasIdentity, isTrue);
      expect(restored.membersLabel, personalized.membersLabel);
      expect(restored.clubLabel, personalized.clubLabel);
      expect(restored.meetup, isEmpty);
      expect(restored.picture, isNull);
      expect(restored.compactLogo, isNull);
      expect(prefs.getKeys().single, isNot(contains(key.email)));
      expect(cache.read(null), isNull);
      expect(
        cache.read((host: 'second', deviceId: key.deviceId, email: key.email)),
        isNull,
      );
      expect(
        cache.read((host: key.host, deviceId: 'two', email: key.email)),
        isNull,
      );
      expect(
        cache.read((host: key.host, deviceId: key.deviceId, email: 'other')),
        isNull,
      );
      await cache.save(key, Association.fromJsonObject(legacy));
      expect(cache.read(key), isNull);
    },
  );
  test('Existing clubs keep the defaults, the logo adapts to the theme', () {
    final old = Association.fromJsonObject({...legacy, 'picture': 'old.png'});
    expect(old.logo(true), 'old.png');
    expect(old.cover, isNull);
    expect(HollyTheme.club(Brightness.light, old.day), same(HollyTheme.light));
    final club = Association.fromJsonObject(branded);
    expect(club.logo(true), 'night.png');
    expect(club.logo(false), 'light.png');
    expect(club.eventCover, 'ride.jpg');
    expect(
      HollyTheme.forClub(Brightness.dark, club).colorScheme.secondary,
      const Color(0xffab82fa),
    );
    expect(
      HollyTheme.club(Brightness.dark, club.night).colorScheme.copper,
      const Color(0xfffa789c),
    );
    expect(
      HollyTheme.club(Brightness.light, club.day).colorScheme.secondary,
      const Color(0xff4a3971),
    );
    expect(
      HollyTheme.club(Brightness.light, {'accent': 'bad'}),
      same(HollyTheme.light),
    );
  });
  test('A different server or a signed out session never inherits a club', () {
    AuthSession session(String host) => AuthSession(
      token: '',
      refreshToken: '',
      deviceId: 'test',
      email: 'rider@example.org',
      host: host,
    );
    final first = session('first'), other = session('other');
    final profile = Profile.fromJson({
      'id': 1,
      'email': first.email,
      'username': 'Pilote',
      'scope': 'Admin',
      'status': 'Enabled',
      'last_login': '2026-12-01T10:00:00Z',
      'association': branded,
    });
    final state = ProfileState(
      profilesLoad: [ProfileLoadSuccessEvent(session: first, profile: profile)],
      usersLoad: const [],
      currentSession: first,
    );
    expect(clubForSession(state, first.key)?.name, 'Riders des Alpes');
    expect(clubForSession(state, other.key), isNull);
    expect(clubForSession(state, null), isNull);
  });
  testWidgets(
    'Club identity is discoverable in the directory on a small phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      SearchDestination? selected;
      Future<void> directory(String label) async {
        final club = Association.fromJsonObject({
          ...branded,
          'picture': null,
          'brand': {
            'clubLabel': label,
            'night': {'accent': '#ab82fa', 'action': '#fa789c'},
          },
        });
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: HollyTheme.club(Brightness.dark, club.night),
            home: ClubScope(
              club: club,
              child: RepaintBoundary(
                key: key,
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: SearchDirectory(
                      items: SearchDestination.values,
                      onSelected: (item) => selected = item,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      }

      await directory('');
      expect(find.text('Mon club'), findsOneWidget);
      final entry = find.text('Identité du club');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      expect(selected, SearchDestination.identity);
      await capture(tester, key, 'annuaire-club');
      await directory('Le local');
      expect(find.text('Le local'), findsOneWidget);
    },
  );
}
