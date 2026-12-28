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
  final roadbook = Association.fromJsonObject({
    ...legacy,
    'picture': 'big.png',
    'brand': {
      'revision': 42,
      'style': 'roadbook',
      'day': {'accent': '#101112', 'action': '#ffda1a', 'onAction': '#101112'},
      'night': {
        'accent': '#ffda1a',
        'action': '#ffda1a',
        'onAction': '#101112',
      },
      'images': {'compactLogo': 'small.png', 'darkLogo': 'white.png'},
      'meetup': 'Le vendredi au local',
      'clubLabel': 'Le local',
      'membersLabel': 'Les pilotes',
    },
  });
  test('Le bouton du carnet conserve le jaune et une encre lisible dans les deux modes', () {
    expect(roadbook.logo(true), 'white.png');
    expect(roadbook.logo(false), 'big.png');
    expect(roadbook.logo(true, compact: true), 'small.png');
    expect(roadbook.clubLabel, 'Le local');
    expect(roadbook.membersLabel, 'Les pilotes');
    for (final mode in Brightness.values) {
      final theme = HollyTheme.forClub(mode, roadbook);
      final scheme = theme.colorScheme;
      expect(scheme.copper, const Color(0xffffda1a));
      expect(scheme.onCopper, const Color(0xff101112));
      expect(scheme.actionInk, scheme.secondary);
      expect(theme.textTheme.titleLarge?.fontFamily, 'Oswald');
      expect(theme.filledButtonTheme.style?.backgroundBuilder, isNull);
      expect(
        HollyTheme.forClub(mode, Association.fromJsonObject(legacy)),
        same(mode == Brightness.dark ? HollyTheme.dark : HollyTheme.light),
      );
    }
  });
  test(
    'Une couleur de texte incohérente ne rend pas les boutons illisibles',
    () {
      final theme = HollyTheme.forClub(
        Brightness.light,
        const Association(
          id: 8,
          name: 'Balades',
          status: 'Enabled',
          style: 'modern',
          day: {
            'action': '#ffffff',
            'onAction': '#ffffff',
            'accent': '#ffffff',
          },
        ),
      );
      expect(theme.colorScheme.onCopper, const Color(0xff101112));
      expect(theme.colorScheme.secondary, const Color(0xff101112));
      expect(theme.textTheme.titleLarge?.fontFamily, 'Inter');
    },
  );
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
      await cache.save(key, roadbook);
      final restored = ClubAppearanceCache(prefs).read(key)!;
      expect(restored.revision, 42);
      expect(restored.day, roadbook.day);
      expect(restored.roadbook, isTrue);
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
      final club = Association.fromJsonObject({
        ...branded,
        'picture': null,
        'brand': {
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
      final entry = find.text('Identité du club');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      expect(selected, SearchDestination.identity);
      await capture(tester, key, 'annuaire-club');
    },
  );
}
