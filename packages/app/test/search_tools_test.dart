import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/search/bloc/recent_tools.dart';
import 'package:hollybike/search/widgets/search_directory.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';

const _account = (
  host: 'https://club.invalid',
  email: 'membre@club.invalid',
  deviceId: 'device',
);

void main() {
  loadVisualFonts();

  test('Boucle, intercom et GPX retrouvent leurs actions', () {
    for (final (query, expected) in [
      ('BOUCLE', SearchDestination.loop),
      ('Créer une boucle', SearchDestination.loop),
      ('intercom', SearchDestination.intercom),
      ('Casque bluetooth', SearchDestination.intercom),
      ('Écran éteint', SearchDestination.intercom),
      ('GPX', SearchDestination.gpx),
      ('Importer un GPX', SearchDestination.solo),
      ('Gravel', SearchDestination.solo),
      ('VAE', SearchDestination.solo),
      ('Batterie vélo', SearchDestination.garage),
      ('Télécharger GPX', SearchDestination.gpx),
      ('filtres de sorties', SearchDestination.filters),
      ('Synchroniser mon agenda', SearchDestination.calendar),
      ('Mon adhésion', SearchDestination.membership),
      ('couverture hors connexion', SearchDestination.downloads),
      ('Dossier de voyage', SearchDestination.downloads),
      ('Rentrer avant', SearchDestination.workshop),
      ('Comparer les créneaux', SearchDestination.workshop),
      ('longue trace', SearchDestination.voyage),
      ('Ma saison', SearchDestination.season),
      ('Importer une activité', SearchDestination.activities),
      ('Capteurs vélo', SearchDestination.sensors),
      ('Composants', SearchDestination.parts),
      ('Mes ascensions', SearchDestination.climbs),
      ('Défis du club', SearchDestination.challenges),
      ('Séances du club', SearchDestination.sessions),
      ('Récit de saison', SearchDestination.seasonBook),
      ('Mon espace moto', SearchDestination.garage),
      ('Photos conservées sur ce téléphone', SearchDestination.history),
      ('Photo privée', SearchDestination.history),
    ]) {
      expect(SearchDestination.values.where((tool) => tool.matches(query)), [
        expected,
      ]);
    }
  });

  test(
    'Trois outils récents par compte et serveur, sans requête enregistrée',
    () async {
      SharedPreferences.setMockInitialValues({});
      final tools = RecentTools(_account);
      addTearDown(tools.close);
      await tools.ready;
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
      for (final item in [
        SearchDestination.history,
        SearchDestination.loop,
        SearchDestination.intercom,
        SearchDestination.gpx,
        SearchDestination.loop,
        SearchDestination.places,
      ]) {
        await tools.record(item);
      }
      const expected = [
        SearchDestination.loop,
        SearchDestination.gpx,
        SearchDestination.intercom,
      ];
      expect(tools.state, expected);
      final key = prefs.getKeys().single;
      expect(key, isNot(contains(_account.email)));
      expect(key, isNot(contains(_account.host)));
      expect(prefs.getStringList(key), ['loop', 'gpx', 'intercom']);

      for (final account in [
        (
          host: _account.host,
          email: 'autre@club.invalid',
          deviceId: _account.deviceId,
        ),
        (
          host: 'https://autre.invalid',
          email: _account.email,
          deviceId: _account.deviceId,
        ),
        null,
      ]) {
        final other = RecentTools(account);
        addTearDown(other.close);
        await other.ready;
        expect(other.state, isEmpty);
      }

      await prefs.setStringList(key, [
        'obsolete',
        'loop',
        'loop',
        'gpx',
        'intercom',
      ]);
      final restored = RecentTools(_account);
      addTearDown(restored.close);
      await restored.ready;
      expect(restored.state, expected);
    },
  );

  testWidgets(
    'Les raccourcis de la saison ne surchargent pas la liste des outils',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: HollyTheme.dark,
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: SearchDirectory(
                  items: SearchDestination.values,
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Réglages et comptes'));
      await tester.pumpAndSettle();
      expect(find.text('Matériel et capteurs'), findsNothing);
      expect(find.text('Préparer les journées').hitTestable(), findsOneWidget);
      await capture(tester, key, 'explorer-outils-voyage');
    },
  );

  testWidgets('Explorer exposes the season and solo trip planner at 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selected = <SearchDestination>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SingleChildScrollView(
              child: SearchDirectory(
                items: SearchDestination.values,
                recent: const [
                  SearchDestination.sensors,
                  SearchDestination.seasonBook,
                ],
                onSelected: selected.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mes deux-roues'), findsOneWidget);
    for (final item in [SearchDestination.season, SearchDestination.voyage]) {
      final label = find.text(item.label);
      await tester.ensureVisible(label);
      await tester.tap(label);
      await tester.pumpAndSettle();
    }
    expect(selected, [SearchDestination.season, SearchDestination.voyage]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Raccourcis au-dessus de la carte, groupes et actions disponibles uniquement',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      SearchDestination? selected;
      Future<void> render({bool filtered = false}) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: HollyTheme.dark,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: SearchDirectory(
                    items: filtered
                        ? const [SearchDestination.intercom]
                        : [
                            for (final item in SearchDestination.values)
                              if (item != SearchDestination.loop) item,
                          ],
                    recent: const [
                      SearchDestination.intercom,
                      SearchDestination.gpx,
                      SearchDestination.loop,
                    ],
                    onSelected: (tool) => selected = tool,
                    filtered: filtered,
                    resume: true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await render();
      expect(find.text('Outils récents'), findsOneWidget);
      expect(find.text('Boucle'), findsNothing);
      expect(find.text('Reprendre ma balade'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('Intercom')).dy,
        lessThan(
          tester.getTopLeft(find.text(SearchDestination.places.label)).dy,
        ),
      );
      await capture(tester, key, 'explorer-outils');
      await tester.tap(find.text('GPX'));
      expect(selected, SearchDestination.gpx);
      await render(filtered: true);
      expect(find.text('Outils récents'), findsNothing);
      expect(find.text(SearchDestination.places.label), findsNothing);
      await tester.tap(find.text(SearchDestination.intercom.label));
      expect(selected, SearchDestination.intercom);
      expect(tester.takeException(), isNull);
    },
  );
}
