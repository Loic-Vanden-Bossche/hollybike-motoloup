import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/profile/rider/garage.dart';
import 'package:hollybike/profile/rider/logbook.dart';
import 'package:hollybike/profile/rider/maintenance/maintenance.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/profile/rider/rider_map.dart';
import 'package:hollybike/profile/rider/rider_service.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const _spec = {
  'brand': 'Honda',
  'model': 'CB500F',
  'cc': 471,
  'year': 2023,
  'tankDl': 171,
  'consumptionDl': 36,
  'fuel': 'E10',
};

RiderJson _data({String? cover}) => {
  'owner': 1,
  'companions': 14,
  'bikes': [
    {'id': 7, 'active': true, 'spec': _spec, 'photo': cover},
    {
      'id': 8,
      'active': false,
      'spec': {
        ..._spec,
        'brand': 'Triumph',
        'model': 'Bonneville T120',
        'cc': 1200,
        'year': 2021,
        'tankDl': 145,
        'consumptionDl': 47,
        'fuel': 'SP98',
      },
    },
  ],
  'records': [
    for (final (i, name) in [
      'Le Granier par la Chartreuse',
      'Traversée des Bauges',
      'Retour par le Semnoz',
      'Les rives du Bourget',
    ].indexed)
      {
        'id': i + 1,
        'title': name,
        'event': [15, 14, 14, 12][i],
        'bike': [7, 7, null, 8][i],
        'date': DateTime(2025, 9, 20 - i).millisecondsSinceEpoch,
        'meters': [65376, 58443, 67113, 58586][i],
      },
  ],
};

class _Fake implements RiderSource {
  final RiderJson data;
  bool offline = false, closed = false;
  int traces = 0;
  final changes = <RiderJson>[];
  _Fake(this.data);
  @override
  Future<MaintenanceBook?> maintenance([int? bike, RiderJson? change]) async =>
      MaintenanceBook.fromJson({
        'bike': bike,
        'name': 'Ma moto',
        'revision': 0,
        'meters': 0,
        'rows': [],
      });
  @override
  Future<Uint8List> invoice(int bike, int id, String type) =>
      throw UnimplementedError();
  @override
  void close() => closed = true;
  @override
  Future<List<RiderJson>> outlines(List<int> ids) async {
    traces++;
    return [];
  }

  @override
  Future<Logbook> load([RiderJson? edit]) async {
    if (offline) throw StateError('offline');
    if (edit != null) {
      changes.add(edit);
      if (edit['action'] == 'assign') {
        final record = (data['records'] as List).firstWhere(
          (e) => e['id'] == edit['journey'],
        );
        record['bike'] = edit['bike'];
      }
    }
    return Logbook.fromJson(data);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late String photo;
  late RiderAtlas atlas;
  setUpAll(() async {
    final bytes = await rootBundle.load(
      'assets/images/placeholder_event_image_summer.jpg',
    );
    photo = base64Encode(bytes.buffer.asUint8List());
    final demo = Platform.environment['RIDER_TRACK_DEMO'];
    final List lines = demo == null
        ? [
            [
              [5.92, 45.55],
              [5.9153, 45.4805],
              [5.913, 45.478],
              [5.8, 45.35],
              [5.75, 45.2],
            ],
            [
              [5.93, 45.55],
              [6.06, 45.68],
              [6.13, 45.89],
            ],
            [
              [6.13, 45.89],
              [6.22, 45.79],
              [5.91, 45.688],
            ],
            [
              [5.88, 45.70],
              [5.83, 45.78],
              [5.88, 45.70],
            ],
          ]
        : jsonDecode(await File(demo).readAsString());
    atlas = await RiderAtlas.build([
      for (final (i, line) in lines.indexed)
        {
          'id': i + 1,
          'lines': [line],
        },
    ], 4);
  });

  test('Le carnet cumule les étapes une fois et sépare chaque moto', () {
    final book = Logbook.fromJson(_data());
    expect(book.outings, 3);
    expect(book.distance(), 249518);
    expect(book.distance(7), 123819);
    expect(book.distance(8), 58586);
    expect(book.years(DateTime(2026, 9, 16)), 0);
    expect(book.years(DateTime(2026, 9, 17)), 1);
    expect(book.active!.range, 475);
  });

  test(
    'Le changement de moto invalide la jauge et conserve les filtres locaux',
    () {
      final book = Logbook.fromJson(_data());
      final standalone = {
        'fuel': 'SP95',
        'avoid': true,
        'reading': {'limit': 52000},
      };
      expect(fuelForBike(null, standalone), isNull);
      final prefs = fuelForBike(book.active, standalone)!;
      expect(prefs['avoid'], true);
      expect(prefs['reading'], isNull);
      expect(prefs['fuel'], 'E10');
      expect(prefs['consumption'], 3.6);
      expect(prefs['bike']['tank'], 17.1);
      prefs['reading'] = {'limit': 24000};
      expect(fuelForBike(book.active, prefs), isNull);
      expect(fuelForBike(book.bike(8), prefs)!['reading'], isNull);
      expect(fuelForBike(null, prefs), {'avoid': true});
    },
  );

  test('Les limites, pays et cols sont détectés sur le téléphone sans relier les étapes', () async {
    expect(atlas.traces.length, 4);
    expect(atlas.countries, contains('France'));
    expect(atlas.departments, containsAll(['Isère', 'Savoie']));
    expect(atlas.passes, contains('Col du Granier'));
    expect(nearPass([(5.0, 45.0), (6.0, 45.0)], (5.5, 45.0)), isFalse);
    final result = await RiderAtlas.build([
      {
        'id': 56,
        'lines': [
          [
            [6.141, 46.204],
            [6.142, 46.205],
          ],
          [
            [7.682, 45.069],
            [7.683, 45.07],
          ],
        ],
      },
    ], 2);
    expect(result.uncharted, 1);
    expect(result.countries, containsAll(['Suisse', 'Italie']));
    expect(result.traces[56]!.length, 2);
    final selected = result.only([56]);
    expect(selected.regionBounds, same(result.regionBounds));
    const geneva = Offset(6.141, 46.204);
    expect(selected.regionBounds['Suisse']!.contains(geneva), isTrue);
    expect(selected.regionBounds['Isère']!.contains(geneva), isFalse);
  });

  Future<GlobalKey> render(
    WidgetTester tester,
    _Fake source, {
    RiderTab initialTab = RiderTab.journal,
    int? fromEvent,
    int? journeyId,
    double width = 390,
    bool day = false,
    double scale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 860);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: day ? HollyTheme.light : HollyTheme.dark,
          debugShowCheckedModeBanner: false,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: scale > 1,
            ),
            child: child!,
          ),
          home: RiderScreen(
            source: source,
            initialTab: initialTab,
            fromEvent: fromEvent,
            journeyId: journeyId,
            buildAtlas: (_, _) async => atlas,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return key;
  }

  test(
    'Un col commun retrouve les deux trajets, sans relier les coupures GPS',
    () async {
      const crossing = [
        [5.918, 45.483],
        [5.9153, 45.4805],
        [5.913, 45.478],
      ];
      final result = await RiderAtlas.build([
        for (final id in [42, -42])
          {
            'id': id,
            'lines': [crossing],
          },
        {
          'id': 43,
          'lines': [
            [
              [6.1, 45.91],
              [6.1, 45.89],
              [181, 0],
              [6.0, 45.62],
              [6.0, 45.63],
            ],
          ],
        },
      ], 4);
      final pass = result.visits.keys.firstWhere(
        (p) => p.name == 'Col du Granier',
      );
      expect(result.visits[pass], {42, -42});
      expect(result.traces[43], hasLength(2));
      expect(result.only([-42, 44]).uncharted, 1);
      expect(result.only([-42]).visits[pass], {-42});
      expect(result.only([43]).visits.containsKey(pass), isFalse);
      expect(result.only([42]).traces.keys, [42]);
    },
  );

  final nativeSketch = TargetPlatformVariant.only(TargetPlatform.linux);
  testWidgets('Le carnet garde la même carte après un long défilement', (
    t,
  ) async {
    final data = _data();
    for (var i = 1; i <= 30; i++) {
      (data['records'] as List).add({
        'id': -i,
        'title': 'Balade privée $i',
        'meters': 12000,
        'date': DateTime(2025, 6, i).millisecondsSinceEpoch,
      });
    }
    await render(t, _Fake(data));
    final sketch = find.byType(AtlasSketch);
    final cover = find.descendant(of: sketch, matching: find.byType(RawImage));
    final image = t.widget<RawImage>(cover).image!;
    final position = Scrollable.of(t.element(sketch)).position;
    position.jumpTo(1600);
    await t.pumpAndSettle();
    expect(sketch.hitTestable(), findsNothing);
    position.jumpTo(0);
    await t.pumpAndSettle();
    expect(t.widget<RawImage>(cover).image, same(image));
    await t.tap(find.text('Club'));
    await t.pumpAndSettle();
    expect(t.widget<RawImage>(cover).image, isNot(same(image)));
    await t.tap(find.text('Explorer'));
    await t.pumpAndSettle();
    expect(t.widget<AtlasSketch>(sketch).preview, isFalse);
    expect(cover, findsNothing);
  }, variant: nativeSketch);

  testWidgets('La vignette suit la taille, le thème et le tracé actif', (
    t,
  ) async {
    Future<RawImage> cover(
      double width,
      bool day,
      int id, {
      bool all = false,
    }) async {
      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 3),
          child: Theme(
            data: day ? HollyTheme.light : HollyTheme.dark,
            child: Center(
              child: SizedBox(
                width: width,
                height: 230,
                child: AtlasSketch(
                  atlas: all ? atlas : atlas.only([1, 2]),
                  recording: id,
                  preview: true,
                ),
              ),
            ),
          ),
        ),
      );
      return t.widget<RawImage>(find.byType(RawImage));
    }

    final original = (await cover(320, true, 1)).image!;
    expect(original.width, 640);
    expect((await cover(320, true, 1)).image, same(original));
    expect((await cover(320, true, 1, all: true)).image, isNot(same(original)));
    final filtered = (await cover(320, true, 1)).image!;
    final night = (await cover(320, false, 1)).image!;
    expect(night, isNot(same(filtered)));
    expect((await cover(320, false, 2)).image, isNot(same(night)));
    expect((await cover(500, false, 2)).image!.width, 1000);
  });

  testWidgets(
    'Explorer une carte, chercher une moto par lieu puis parcourir les tracés',
    (t) async {
      final key = await render(t, _Fake(_data()));
      await t.tap(find.text('Explorer'));
      await t.pumpAndSettle();
      expect(find.text('4 trajets · 249,5 km'), findsOneWidget);
      await capture(t, key, 'routes-ensemble');
      await t.tap(find.text('Choisir un trajet'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Honda isere 2025');
      await t.pumpAndSettle();
      expect(find.text('Le Granier par la Chartreuse'), findsOneWidget);
      expect(find.text('Les rives du Bourget'), findsNothing);
      await capture(t, key, 'routes-recherche');
      await t.enterText(find.byType(TextField), 'Bordeaux');
      await t.pumpAndSettle();
      expect(find.textContaining('Aucun trajet trouvé'), findsOneWidget);
      await t.tap(find.byTooltip('Effacer'));
      await t.pumpAndSettle();
      await t.tap(find.text('Le Granier par la Chartreuse'));
      await t.pumpAndSettle();
      expect(find.text('1 / 4'), findsOneWidget);
      expect(find.text('Honda CB500F'), findsOneWidget);
      await capture(t, key, 'routes-detail');
      await t.tap(find.byTooltip('Trajet suivant'));
      await t.pumpAndSettle();
      expect(find.text('Traversée des Bauges'), findsOneWidget);
      await t.fling(
        find.text('Traversée des Bauges'),
        const Offset(-240, 0),
        900,
      );
      await t.pumpAndSettle();
      expect(find.text('Retour par le Semnoz'), findsOneWidget);
      await t.tap(find.text('Vue d’ensemble'));
      await t.pumpAndSettle();
      expect(find.text('Choisir un trajet'), findsOneWidget);
      final map = find.byType(AtlasSketch);
      final center = t.getCenter(map);
      final size = t.getSize(map);
      // The test fixture's southern endpoint lies in the lower left of the map.
      final extent = size.height * .73;
      await t.tapAt(center + Offset(-extent * .235, extent * .5));
      await t.pumpAndSettle();
      expect(find.text('Le Granier par la Chartreuse'), findsOneWidget);
      await t.tap(find.byTooltip('Recentrer'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
    variant: nativeSketch,
  );

  testWidgets('Un col ouvre uniquement les trajets qui y passent', (t) async {
    final key = await render(t, _Fake(_data()), day: true);
    await t.tap(find.text('Cols repérés'));
    await t.pumpAndSettle();
    await t.tap(find.text('Col du Granier'));
    await t.pumpAndSettle();
    expect(find.text('Le Granier par la Chartreuse'), findsOneWidget);
    expect(find.text('Traversée des Bauges'), findsNothing);
    expect(find.text('Vue d’ensemble'), findsNothing);
    expect(find.text('Voir la sortie'), findsOneWidget);
    await capture(t, key, 'routes-col');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Mes découvertes'), findsOneWidget);
  }, variant: nativeSketch);

  testWidgets('Carte de sortie, texte agrandi et rotation', (t) async {
    final key = await render(
      t,
      _Fake(_data()),
      fromEvent: 14,
      width: 320,
      scale: 1.8,
    );
    await t.tap(find.byType(AtlasSketch));
    await t.pumpAndSettle();
    expect(find.text('2 trajets · 125,6 km'), findsOneWidget);
    await t.tap(find.byTooltip('Rechercher un trajet'));
    await t.pumpAndSettle();
    expect(find.text('Le Granier par la Chartreuse'), findsNothing);
    await t.tap(find.text('Retour par le Semnoz'));
    await t.pumpAndSettle();
    await capture(t, key, 'routes-etroit');
    t.view.physicalSize = const Size(720, 320);
    await t.pumpAndSettle();
    await capture(t, key, 'routes-paysage');
    expect(find.text('Retour par le Semnoz'), findsOneWidget);
    expect(t.takeException(), isNull);
  }, variant: nativeSketch);

  testWidgets('Accès direct au garage sans charger les tracés', (tester) async {
    final source = _Fake(_data());
    await render(tester, source, initialTab: RiderTab.garage);
    expect(find.text('Honda CB500F').hitTestable(), findsOneWidget);
    expect(source.traces, 0);
    await tester.tap(find.byType(Tab).first);
    await tester.pumpAndSettle();
    expect(source.traces, 1);
    expect(find.text('3 balades'), findsOneWidget);
  });

  testWidgets(
    'Carnet depuis une sortie → étapes de la sortie → tous les trajets',
    (tester) async {
      final source = _Fake(_data());
      final key = await render(tester, source, fromEvent: 14);
      expect(find.text('Traversée des Bauges'), findsOneWidget);
      expect(find.text('Retour par le Semnoz'), findsOneWidget);
      expect(find.text('Le Granier par la Chartreuse'), findsNothing);
      await capture(tester, key, 'carnet-sortie');
      await tester.tap(find.text('Retour par le Semnoz'));
      await tester.pumpAndSettle();
      expect(find.text('Revenir à la sortie'), findsOneWidget);
      Navigator.of(tester.element(find.text('Revenir à la sortie'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voir tout le carnet'));
      await tester.pumpAndSettle();
      expect(find.text('3 balades'), findsOneWidget);
    },
  );

  testWidgets('Depuis le bilan, seul le trajet sélectionné est ouvert', (
    tester,
  ) async {
    await render(tester, _Fake(_data()), journeyId: 2);
    expect(find.text('Traversée des Bauges'), findsOneWidget);
    expect(find.text('Retour par le Semnoz'), findsNothing);
    expect(find.text('58,4 km'), findsOneWidget);
    await tester.tap(find.text('Traversée des Bauges'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir la sortie du club'), findsOneWidget);
  });

  testWidgets('Le filtre privé isole les balades locales du club', (
    tester,
  ) async {
    final data = _data();
    (data['records'] as List).insert(0, {
      'id': -15,
      'title': 'Lac en solo',
      'meters': 12000,
      'date': DateTime(2026, 9, 20).millisecondsSinceEpoch,
    });
    final source = _Fake(data);
    final key = await render(tester, source);
    expect(find.text('4 balades'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Privés'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privés'));
    await tester.pumpAndSettle();
    expect(find.text('Lac en solo'), findsOneWidget);
    expect(find.text('12 km'), findsOneWidget);
    expect(find.text('14 compagnons'), findsNothing);
    expect(find.text('Retour par le Semnoz'), findsNothing);
    await capture(tester, key, 'carnet-prive');
    await tester.tap(find.text('Club'));
    await tester.pumpAndSettle();
    expect(find.text('Lac en solo'), findsNothing);
    expect(find.text('Le Granier par la Chartreuse'), findsOneWidget);
  });

  for (final (name, width, scale, day) in [
    ('night', 390.0, 1.0, false),
    ('day', 390.0, 1.0, true),
    ('narrow', 320.0, 1.8, false),
  ]) {
    testWidgets('Carnet, garage et badges · $name', (tester) async {
      final source = _Fake(_data(cover: photo));
      final key = await render(
        tester,
        source,
        width: width,
        scale: scale,
        day: day,
      );
      expect(find.text('3 balades'), findsOneWidget);
      expect(find.text('14 compagnons'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, key, 'journal-$name');
      await tester.tap(find.byType(Tab).at(1));
      await tester.pumpAndSettle();
      final bike = tester.widget<Garage>(find.byType(Garage)).book.active!;
      await tester.runAsync(() async {
        await precacheImage(MemoryImage(bike.photo!), key.currentContext!);
      });
      await tester.pumpAndSettle();
      await capture(tester, key, 'garage-$name');
      expect(find.text('Honda CB500F'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(Tab).at(2));
      await tester.pumpAndSettle();
      expect(find.text('Premiers tours'), findsOneWidget);
      if (width == 320) expect(find.text('Mes badges'), findsOneWidget);
      await capture(tester, key, 'badges-$name');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Historique → sélectionner une moto, recalculer la distance, consulter les cols',
    (tester) async {
      final source = _Fake(_data());
      final key = await render(tester, source);
      await tester.tap(find.text('Cols repérés'));
      await tester.pumpAndSettle();
      expect(find.text('Col du Granier'), findsOneWidget);
      await capture(tester, key, 'passes');
      Navigator.pop(tester.element(find.text('Col du Granier')));
      await tester.pumpAndSettle();
      final item = find.byKey(const ValueKey('record-3'));
      await tester.scrollUntilVisible(
        item,
        225,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
      await capture(tester, key, 'assign');
      await tester.tap(find.text('Honda CB500F').last);
      await tester.pumpAndSettle();
      expect(source.changes.single, {
        'action': 'assign',
        'journey': 3,
        'bike': 7,
      });
      expect(Logbook.fromJson(source.data).distance(7), 190932);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Modifier une fiche, annuler un retrait et changer de moto', (
    tester,
  ) async {
    final source = _Fake(_data());
    await render(tester, source);
    await tester.tap(find.byType(Tab).at(1));
    await tester.pumpAndSettle();
    Future<void> tap(Finder control) async {
      await tester.ensureVisible(control);
      await tester.tap(control);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Carnet d’entretien').first);
    expect(find.text('Renseigner le compteur'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final menu = find.byTooltip('Gérer Honda CB500F');
    await tap(menu);
    await tap(find.text('Retirer du garage'));
    await tap(find.text('Annuler'));
    expect(source.changes, isEmpty);
    await tap(menu);
    await tap(find.text('Modifier la fiche'));
    expect(find.text('CB500F'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('model')), 'CB500X');
    await tap(find.text('Enregistrer'));
    expect(source.changes.single['bike'], 7);
    expect(source.changes.single['spec'], {..._spec, 'model': 'CB500X'});
    await tap(find.text('Utiliser cette moto'));
    expect(source.changes.last, {'action': 'select', 'bike': 8});
    expect(tester.takeException(), isNull);
  });

  testWidgets('Création, validation locale et décimales françaises', (
    tester,
  ) async {
    final source = _Fake({
      'owner': 1,
      'companions': 0,
      'records': [],
      'bikes': [],
    });
    final key = await render(tester, source);
    await tester.tap(find.text('Ajouter ma moto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter une moto'));
    await tester.pumpAndSettle();
    final submit = find.text('Enregistrer');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(source.changes, isEmpty);
    expect(find.text('Champ requis'), findsNWidgets(6));
    for (final field in {
      'brand': 'Moto Guzzi',
      'model': 'V7',
      'year': '2023',
      'cc': '853',
      'tankDl': '21',
      'consumptionDl': '4,9',
    }.entries) {
      final finder = find.byKey(ValueKey(field.key));
      await tester.ensureVisible(finder);
      await tester.enterText(finder, field.value);
    }
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    expect(find.text('Champ requis'), findsNothing);
    await capture(tester, key, 'edit');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(source.changes.single['spec']['consumptionDl'], 49);
    expect(source.changes.single['spec']['tankDl'], 210);
    expect(find.byType(BikeEditor), findsNothing);
  });
  testWidgets(
    'Le carnet permet de réessayer après une panne et ferme les appels à la sortie',
    (tester) async {
      final source = _Fake(_data())..offline = true;
      await render(tester, source);
      source.offline = false;
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(find.text('3 balades'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(source.closed, isTrue);
    },
  );
}
