import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/search/widgets/search_directory.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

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
