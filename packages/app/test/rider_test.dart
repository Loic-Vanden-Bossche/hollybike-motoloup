import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/profile/rider/achievements.dart';
import 'package:hollybike/profile/rider/garage.dart';
import 'package:hollybike/profile/rider/journal_filter.dart';
import 'package:hollybike/profile/rider/logbook.dart';
import 'package:hollybike/profile/rider/maintenance/maintenance.dart';
import 'package:hollybike/profile/rider/maintenance/maintenance_page.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/profile/rider/rider_map.dart';
import 'package:hollybike/profile/rider/rider_service.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user_journey/type/journey_order.dart';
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
    {'id': 7, 'active': true, 'services': 0, 'spec': _spec, 'photo': cover},
    {
      'id': 8,
      'active': false,
      'services': 0,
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
      if (edit['action'] == 'archive' || edit['action'] == 'restore') {
        final bike = (data['bikes'] as List).firstWhere(
          (b) => b['id'] == edit['bike'],
        );
        bike['archived'] = edit['action'] == 'archive';
        bike['active'] = false;
      }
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

class _DelayedClub extends _Fake implements LocalJournal {
  _DelayedClub(super.data);
  final ready = Completer<void>();

  @override
  Future<Logbook> localBook() async => Logbook.local(
    1,
    (data['records'] as List).cast<RiderJson>().where((r) => r['id'] < 0),
  );

  @override
  Future<Logbook> load([RiderJson? edit]) async {
    await ready.future;
    return super.load(edit);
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

  test(
    'Le compteur remplace les kilomètres privés sans les compter deux fois',
    () {
      final base = MaintenanceBook.fromJson({
        'bike': 7,
        'name': 'Honda',
        'revision': 2,
        'reading': 1000,
        'meters': 25000,
        'rows': [],
      });
      final restored = base.withLocalMeters(300000);
      expect(restored.meters, 1325000);
      expect(restored.withLocalMeters(300000).meters, 1325000);
      expect(restored.withLocalMeters(0).meters, 1025000);
    },
  );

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
    'Recherche combinée par destination, moto et date avec tri des mesures',
    () {
      final data = _data();
      final rows = (data['records'] as List).cast<RiderJson>();
      rows.first.addAll({
        'destination': 'Chambéry',
        'seconds': 15,
        'ascent': 950,
      });
      rows[1].addAll({'step': 'Tour des lacs', 'seconds': 40, 'ascent': 74});
      final book = Logbook.fromJson(data);
      final filter = JournalFilter(JournalScope.club);
      addTearDown(filter.input.dispose);
      List<int> ids() => filter.select(book, atlas).map((r) => r.id).toList();
      filter.input.text = 'chambery HONDA septembre 2025';
      expect(ids(), [1]);
      filter.input.text = 'lacs';
      expect(ids(), [2]);
      filter.input.clear();
      filter.order = JourneyOrder.duration;
      expect(ids(), [2, 1, 3, 4]);
      filter.order = JourneyOrder.climb;
      expect(ids(), [1, 2, 3, 4]);
      filter.order = JourneyOrder.distance;
      expect(ids(), [3, 1, 4, 2]);
      filter.order = JourneyOrder.oldest;
      filter.bike = 7;
      expect(ids(), [2, 1]);
      filter.month = DateTime(2024, 9);
      expect(ids(), isEmpty);
      filter.reset();
      expect(ids(), [1, 2, 3, 4]);
    },
  );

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
      final renamed = Bike.fromJson({
        'id': 7,
        'active': true,
        'spec': {..._spec, 'model': 'CB500 F'},
      });
      final updated = fuelForBike(renamed, prefs)!;
      expect(updated['reading'], prefs['reading']);
      expect(updated['bike']['name'], renamed.title);
      expect(fuelForBike(renamed, updated), isNull);
      final changed = Bike.fromJson({
        'id': 7,
        'active': true,
        'spec': {..._spec, 'tankDl': 200},
      });
      expect(fuelForBike(changed, updated)!['reading'], isNull);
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
    RiderAtlas? routes,
    int? fromEvent,
    int? journeyId,
    double width = 390,
    bool day = false,
    double scale = 1,
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 860);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: theme ?? (day ? HollyTheme.light : HollyTheme.dark),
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
            buildAtlas: (_, _) async => routes ?? atlas,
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
      expect(result.passAreas[pass], anyOf('Isère', 'Savoie'));
      expect(result.only([-42]).passAreas[pass], result.passAreas[pass]);
      expect(result.only([43]).passAreas.containsKey(pass), isFalse);
      expect(result.traces[43], hasLength(2));
      expect(result.only([-42, 44]).uncharted, 1);
      expect(result.only([-42]).visits[pass], {-42});
      expect(result.only([43]).visits.containsKey(pass), isFalse);
      expect(result.only([42]).traces.keys, [42]);
    },
  );

  final nativeSketch = TargetPlatformVariant.only(TargetPlatform.linux);
  group('Carnet papier', () {
    // Keep distinct rides, including close starts and closed loops. The
    // short samples on either side of each pass enable real pass detection.
    const rides = <(String, int, List<RoadPoint>)>[
      (
        'Les balcons de Chartreuse',
        86400,
        [
          (5.92, 45.57),
          (5.95, 45.54),
          (5.93, 45.51),
          (5.918, 45.483),
          (5.9153, 45.4805),
          (5.913, 45.478),
          (5.897, 45.457),
          (5.86, 45.45),
          (5.84, 45.411),
          (5.83, 45.394),
          (5.833, 45.368),
          (5.834, 45.365),
          (5.838, 45.361),
          (5.815, 45.342),
          (5.77, 45.32),
          (5.754, 45.335),
          (5.732, 45.38),
          (5.745, 45.412),
          (5.809, 45.453),
          (5.78, 45.51),
          (5.805, 45.545),
          (5.87, 45.54),
          (5.92, 45.57),
        ],
      ),
      (
        'À travers les Bauges',
        105800,
        [
          (5.92, 45.57),
          (6.05, 45.65),
          (6.13, 45.89),
          (6.24, 45.81),
          (6.24476, 45.80845),
          (6.25, 45.802),
          (6.31, 45.74),
          (6.22, 45.6),
          (5.92, 45.57),
        ],
      ),
      (
        'Le long de la Seine',
        58400,
        [
          (2.35, 48.86),
          (2.31, 48.87),
          (2.29, 48.91),
          (2.24, 48.94),
          (2.09, 48.99),
          (2.05, 48.98),
          (2.15, 48.88),
          (2.35, 48.86),
        ],
      ),
      (
        'Corniche de l’Estérel',
        78000,
        [
          (6.76, 43.42),
          (6.82, 43.43),
          (6.942, 43.485),
          (6.94426, 43.4874),
          (6.946, 43.49),
          (6.96, 43.54),
          (6.8, 43.58),
          (6.76, 43.42),
        ],
      ),
      (
        'Du Vercors à la Drôme',
        145200,
        [
          (5.72, 45.19),
          (5.45, 45.06),
          (5.38, 44.91),
          (5.31, 44.82),
          (5.48, 44.89),
          (5.65, 45.01),
          (5.72, 45.19),
        ],
      ),
    ];
    int rideId(int index) => index == rides.length - 1 ? -1 : index + 1;
    late RiderAtlas france;
    setUpAll(() async {
      france = await RiderAtlas.build([
        for (final (i, ride) in rides.indexed)
          {
            'id': rideId(i),
            'lines': [
              [
                for (final (x, y) in ride.$3) [x, y],
              ],
            ],
          },
      ], rides.length);
    });

    _Fake touring() => _Fake({
      ..._data(),
      'records': [
        for (final (i, ride) in rides.indexed)
          {
            'id': rideId(i),
            'title': ride.$1,
            'meters': ride.$2,
            'date': DateTime(2026, 9, 20 - i).millisecondsSinceEpoch,
            'bike': 7,
            if (rideId(i) > 0) 'event': i + 1,
          },
      ],
    });

    Future<void> openDiscovery(WidgetTester t, String label) async {
      final item = find.text(label);
      await t.scrollUntilVisible(
        item,
        180,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    testWidgets('Départements · tri, recherche sans accent et trajets liés', (
      t,
    ) async {
      final key = await render(t, touring(), routes: france);
      await openDiscovery(t, 'Départements');
      await capture(t, key, 'departements');
      await t.tap(find.byTooltip('Trier les lieux'));
      await t.pumpAndSettle();
      await t.tap(find.text('Ordre alphabétique'));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('Drôme')).dy,
        lessThan(t.getTopLeft(find.text('Isère')).dy),
      );
      await t.enterText(find.byType(TextField), 'introuvable');
      await t.pumpAndSettle();
      expect(find.textContaining('Aucun lieu'), findsOneWidget);
      await t.tap(find.byTooltip('Effacer'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'isere');
      await t.pumpAndSettle();
      expect(find.text('1 résultat'), findsOneWidget);
      await t.tap(find.text('Isère'));
      await t.pumpAndSettle();
      final map = t.widget<RiderMap>(find.byType(RiderMap));
      expect(map.title, 'Isère');
      expect(
        map.atlas.traces.keys,
        unorderedEquals(
          france.visits.entries.firstWhere((e) => e.key.name == 'Isère').value,
        ),
      );
    }, variant: nativeSketch);

    testWidgets('Pays · carte et sources limitées au carnet privé', (t) async {
      final key = await render(t, touring(), routes: france);
      await t.tap(find.text('Privés'));
      await t.pumpAndSettle();
      await openDiscovery(t, 'Pays');
      await capture(t, key, 'pays');
      expect(find.text('France'), findsOneWidget);
      await t.tap(find.text('Estimations GPS et sources'));
      await t.pumpAndSettle();
      expect(find.textContaining('Etalab'), findsOneWidget);
      await t.tap(find.text('Voir sur la carte'));
      await t.pumpAndSettle();
      final map = t.widget<RiderMap>(find.byType(RiderMap));
      expect(map.atlas.traces.keys, [-1]);
    }, variant: nativeSketch);

    testWidgets('Cols · le lieu conduit aux seuls trajets concernés', (
      t,
    ) async {
      final key = await render(t, touring(), routes: france, day: true);
      await openDiscovery(t, 'Cols repérés');
      await capture(t, key, 'cols');
      await t.tap(find.text('Col du Granier'));
      await t.pumpAndSettle();
      final map = t.widget<RiderMap>(find.byType(RiderMap));
      expect(map.atlas.traces.keys, [1]);
    }, variant: nativeSketch);

    testWidgets(
      'La recherche reste utilisable avec texte agrandi et clavier ouvert',
      (t) async {
        final key = await render(
          t,
          touring(),
          routes: france,
          width: 320,
          scale: 1.8,
        );
        await openDiscovery(t, 'Départements');
        await t.enterText(find.byType(TextField), 'savoie');
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        await t.pumpAndSettle();
        expect(t.testTextInput.isVisible, isTrue);
        expect(find.text('Savoie'), findsOneWidget);
        await capture(t, key, 'departements-etroit');
        expect(t.takeException(), isNull);
      },
      variant: nativeSketch,
    );

    for (final mode in ['jour', 'nuit']) {
      testWidgets('De la vignette à la boucle sélectionnée · $mode', (t) async {
        final source = touring();
        final key = await render(
          t,
          source,
          routes: france,
          day: mode == 'jour',
        );
        AtlasSketch map() => t.widget<AtlasSketch>(find.byType(AtlasSketch));
        expect(map().preview, isTrue);
        expect(
          map().atlas.departments,
          containsAll(['Savoie', 'Isère', 'Var']),
        );
        expect(
          map().atlas.passes,
          containsAll(['Col du Granier', 'Col du Cucheron']),
        );
        await capture(t, key, 'carnet-vignette-$mode');
        await t.tap(find.text('Explorer'));
        await t.pumpAndSettle();
        expect(map().preview, isFalse);
        expect(map().atlas.traces, france.traces);
        expect(map().recording, isNull);
        await capture(t, key, 'carnet-france-$mode');
        await t.tap(find.text('Choisir un trajet'));
        await t.pumpAndSettle();
        await t.tap(find.text(rides.first.$1));
        await t.pumpAndSettle();
        expect(map().recording, rideId(0));
        expect(find.text(rides.first.$1), findsOneWidget);
        await capture(t, key, 'carnet-chartreuse-$mode');
        expect(t.takeException(), isNull);
      }, variant: nativeSketch);
    }
  });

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

  Future<void> scrollJournal(
    WidgetTester t,
    String label, {
    bool up = false,
  }) async {
    await t.scrollUntilVisible(
      find.text(label),
      up ? -200 : 200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
  }

  test(
    'Le bilan privé conserve son identifiant local sans mélanger les sorties',
    () {
      final filter = JournalFilter(JournalScope.selection);
      addTearDown(filter.input.dispose);
      final book = Logbook.local(1, [
        {'id': -2, 'date': 100},
        {'id': 2, 'event': 5, 'date': 110},
      ]);
      expect(filter.select(book, null, journey: -2).single.id, -2);
      expect(filter.select(book, null, event: 5).single.id, 2);
      expect(filter.select(book, null), isEmpty);
    },
  );

  testWidgets(
    'Carnet depuis une sortie → étapes de la sortie → tous les trajets',
    (tester) async {
      final source = _Fake(_data());
      final key = await render(tester, source, fromEvent: 14);
      expect(find.text('Mes découvertes'), findsOneWidget);
      expect(find.text('La centaine'), findsOneWidget);
      expect(find.text('Premiers tours'), findsNothing);
      await scrollJournal(tester, 'Retour par le Semnoz');
      expect(find.text('Traversée des Bauges'), findsOneWidget);
      expect(find.text('Retour par le Semnoz'), findsOneWidget);
      expect(find.text('Le Granier par la Chartreuse'), findsNothing);
      await capture(tester, key, 'carnet-sortie');
      await tester.tap(find.text('Retour par le Semnoz'));
      await tester.pumpAndSettle();
      expect(find.text('Revenir à la sortie'), findsOneWidget);
      Navigator.of(tester.element(find.text('Revenir à la sortie'))).pop();
      await tester.pumpAndSettle();
      await scrollJournal(tester, 'Voir tout le carnet', up: true);
      await tester.tap(find.text('Voir tout le carnet'));
      await tester.pumpAndSettle();
      expect(find.text('3 balades'), findsOneWidget);
    },
  );

  testWidgets('Depuis le bilan, seul le trajet sélectionné est ouvert', (
    tester,
  ) async {
    await render(tester, _Fake(_data()), journeyId: 2);
    await scrollJournal(tester, 'Traversée des Bauges');
    expect(find.text('Traversée des Bauges'), findsOneWidget);
    expect(find.text('Retour par le Semnoz'), findsNothing);
    // Both the selected total and the journey card show this distance.
    expect(find.text('58,4 km'), findsNWidgets(2));
    await tester.tap(find.text('Traversée des Bauges'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir la sortie du club'), findsOneWidget);
  });

  testWidgets(
    'Le filtre du carnet reste utilisable en paysage avec le texte à 200 %',
    (t) async {
      await render(t, _Fake(_data()), width: 320, scale: 2);
      final open = find.byTooltip('Trier et filtrer');
      await t.ensureVisible(open);
      await t.pumpAndSettle();
      await t.tap(open);
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(480, 200);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final apply = find.text('Appliquer');
      await t.ensureVisible(apply);
      await t.pumpAndSettle();
      expect(apply.hitTestable(), findsOneWidget);
      await t.tap(apply);
      await t.pumpAndSettle();
      expect(find.text('Appliquer'), findsNothing);
    },
    variant: nativeSketch,
  );

  testWidgets(
    'La recherche, le tri, la moto et le mois restent après la carte',
    (t) async {
      final data = _data();
      data['records'][0]['destination'] = 'Chambéry';
      final key = await render(t, _Fake(data));
      Future<void> tap(Finder item) async {
        if (item.hitTestable().evaluate().isEmpty) {
          await t.ensureVisible(item);
          await t.pumpAndSettle();
        }
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap(find.text('Club'));
      await tap(find.byTooltip('Rechercher un trajet'));
      await t.enterText(find.byType(TextField), 'chambery');
      await t.pumpAndSettle();
      await tap(find.byTooltip('Trier et filtrer'));
      await tap(find.text('Plus récents'));
      await tap(find.text('Distance décroissante'));
      await tap(find.text('Toutes les motos'));
      await tap(find.text('Honda CB500F').last);
      await tap(find.text('Tous les mois'));
      await tap(find.text('Septembre 2025').last);
      await capture(t, key, 'carnet-filtres');
      await tap(find.text('Appliquer'));
      await tap(find.text('Explorer'));
      expect(t.widget<RiderMap>(find.byType(RiderMap)).atlas.traces.keys, [1]);
      await t.pageBack();
      await t.pumpAndSettle();
      final position = Scrollable.of(t.element(find.byType(AtlasSketch)))
          .position;
      position.jumpTo(position.minScrollExtent);
      await t.pumpAndSettle();
      final filter = t
          .widget<JournalControls>(find.byType(JournalControls))
          .filter;
      expect(filter.scope, JournalScope.club);
      expect(find.text('chambery'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Honda CB500F'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Septembre 2025'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Distance'), findsOneWidget);
      expect(find.text('1 trajet'), findsOneWidget);
      expect(find.text('14 compagnons'), findsNothing);
      await tap(find.byTooltip('Trier et filtrer'));
      await tap(find.text('Réinitialiser'));
      await tap(find.byTooltip('Fermer'));
      expect(filter.bike, 7);
      expect(filter.order, JourneyOrder.distance);
      await tap(find.byTooltip('Trier et filtrer'));
      await tap(find.text('Réinitialiser'));
      await tap(find.text('Appliquer'));
      expect(filter.bike, isNull);
      expect(filter.month, isNull);
      expect(filter.order, JourneyOrder.newest);
      expect(filter.scope, JournalScope.club);
      expect(filter.input.text, 'chambery');
      await t.enterText(find.byType(TextField), 'Biarritz');
      await t.pumpAndSettle();
      await capture(t, key, 'carnet-recherche-vide');
      await tap(find.text('Effacer les filtres'));
      expect(filter.scope, JournalScope.club);
      expect(filter.input.text, isEmpty);
      expect(filter.searching, isFalse);
    },
    variant: nativeSketch,
  );

  Future<void> openPending(WidgetTester t, _DelayedClub source) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 950);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        home: RiderScreen(
          source: source,
          buildAtlas: (rows, total) async => const RiderAtlas(),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
  }

  testWidgets(
    'Le carnet permet de lire le privé avant le club, même en cas d’échec',
    (t) async {
      final data = _data();
      (data['records'] as List).add({
        'id': -1,
        'title': 'Lac en solo',
        'meters': 18500,
        'date': DateTime(2026, 1, 1).millisecondsSinceEpoch,
      });
      final source = _DelayedClub(data)..offline = true;
      await openPending(t, source);
      expect(find.textContaining('Bilan provisoire'), findsOneWidget);
      expect(find.text('Lac en solo'), findsOneWidget);
      expect(find.text('0 compagnon'), findsNothing);
      await t.tap(find.text('Privés'));
      await t.pump();
      source.ready.complete();
      await t.pumpAndSettle();
      expect(find.text('Données du club indisponibles'), findsOneWidget);
      expect(find.text('Lac en solo'), findsOneWidget);
      source.offline = false;
      await t.tap(find.text('Réessayer'));
      await t.pumpAndSettle();
      expect(find.text('Données du club indisponibles'), findsNothing);
      expect(
        t.widget<JournalControls>(find.byType(JournalControls)).filter.scope,
        JournalScope.solo,
      );
      expect(find.text('Lac en solo'), findsOneWidget);
      expect(find.text('14 compagnons'), findsNothing);
      await t.tap(find.text('Tous'));
      await t.pumpAndSettle();
      expect(find.text('14 compagnons'), findsOneWidget);
      expect(find.text('4 balades'), findsOneWidget);
      expect(find.text('268 km'), findsOneWidget);
    },
  );

  testWidgets(
    'Les trajets du club rejoignent le carnet sans décaler la balade lue',
    (t) async {
      final data = _data();
      for (var i = 1; i <= 30; i++) {
        (data['records'] as List).add({
          'id': -i,
          'title': 'Balade $i',
          'meters': 1000 * i,
          'date': DateTime(2024, 1, i).millisecondsSinceEpoch,
        });
      }
      final source = _DelayedClub(data);
      await openPending(t, source);
      final item = find.text('Balade 22');
      await t.scrollUntilVisible(
        item,
        225,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pump(const Duration(milliseconds: 400));
      final y = t.getTopLeft(item).dy;
      source.ready.complete();
      await t.pumpAndSettle();
      expect(item.hitTestable(), findsOneWidget);
      expect(t.getTopLeft(item).dy, closeTo(y, 2));
      await t.scrollUntilVisible(
        find.text('Tous'),
        -320,
        scrollable: find.byWidget(Scrollable.of(t.element(item)).widget),
      );
      await t.pumpAndSettle();
      expect(find.text('33 balades'), findsOneWidget);
    },
  );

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
    expect(find.text('12 km'), findsNWidgets(2));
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
    ('club-night', 390.0, 1.0, false),
    ('club-day', 390.0, 1.0, true),
  ]) {
    testWidgets('Carnet, garage et badges · $name', (tester) async {
      final source = _Fake(_data(cover: photo));
      final club = name.startsWith('club')
          ? HollyTheme.club(
              day ? Brightness.light : Brightness.dark,
              day
                  ? const {'accent': '#782C92', 'action': '#A03056'}
                  : const {'accent': '#D591FF', 'action': '#FF8EA3'},
            )
          : null;
      final key = await render(
        tester,
        source,
        width: width,
        scale: scale,
        day: day,
        theme: club,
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
      if (club != null) {
        expect(
          tester.widget<Text>(find.text('●  Moto active')).style?.color,
          club.colorScheme.onSecondary,
        );
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(Tab).at(2));
      await tester.pumpAndSettle();
      await capture(tester, key, 'badges-$name');
      expect(find.text('Premiers tours'), findsOneWidget);
      if (width == 320) expect(find.text('Mes badges'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Les badges ouvrent les cols comptés et le carnet de la bonne moto',
    (t) async {
      final data = _data();
      data['bikes'][0]['services'] = 0;
      data['bikes'][1]['services'] = 3;
      await render(t, _Fake(data), initialTab: RiderTab.badges);
      Future<void> tap(Finder item) async {
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      Future<void> select(String topic, String name) async {
        await tap(find.byTooltip('Filtrer par thème'));
        await tap(find.text(topic).last);
        final item = find.byKey(ValueKey('badge-$name'));
        await t.scrollUntilVisible(
          item,
          225,
          scrollable: find
              .descendant(
                of: find.byType(Achievements),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await t.pumpAndSettle();
        await tap(item);
      }

      await select('Exploration', 'Au sommet');
      expect(find.text('Prochaine étape'), findsOneWidget);
      await tap(find.text('Voir les cols'));
      await tap(find.text('Col du Granier'));
      expect(t.widget<RiderMap>(find.byType(RiderMap)).atlas.traces.keys, [1]);
      await t.pageBack();
      await t.pumpAndSettle();
      await select('Garage', 'Carnet d’entretien');
      await tap(find.text('Ouvrir le carnet d’entretien'));
      expect(t.widget<MaintenancePage>(find.byType(MaintenancePage)).bike, 8);
    },
    variant: nativeSketch,
  );

  testWidgets('Badges · niveaux, filtres, paliers et accès au garage', (
    t,
  ) async {
    final key = await render(
      t,
      _Fake(_data(cover: photo)),
      initialTab: RiderTab.badges,
      day: true,
    );
    Future<void> tap(Finder item) async {
      await t.tap(item);
      await t.pumpAndSettle();
    }

    Future<void> dismiss() async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    expect(find.textContaining('sur 65 débloqués'), findsOneWidget);
    expect(find.byType(Achievements), findsOneWidget);
    await tap(find.byKey(const ValueKey('rider-levels')));
    expect(find.text('Les 20 niveaux'), findsOneWidget);
    await capture(t, key, 'niveaux');
    await dismiss();
    await tap(find.byKey(const ValueKey('next-badge')));
    expect(find.text('Voir les départements'), findsOneWidget);
    await dismiss();
    await tap(find.text('À gagner'));
    expect(find.text('Premiers tours'), findsNothing);
    expect(find.text('Habitué du club'), findsOneWidget);
    await tap(find.byKey(const ValueKey('badge-Habitué du club')));
    expect(find.text('Carnet de légende'), findsOneWidget);
    await capture(t, key, 'badge-serie');
    await dismiss();
    await tap(find.text('Obtenus'));
    expect(find.text('Premiers tours'), findsOneWidget);
    expect(find.text('Habitué du club'), findsNothing);
    await tap(find.byTooltip('Filtrer par thème'));
    await capture(t, key, 'badges-themes');
    await tap(find.text('Garage').last);
    expect(find.text('Premiers tours'), findsNothing);
    await tap(find.byKey(const ValueKey('badge-En tandem')));
    await tap(find.text('Ouvrir le garage'));
    expect(find.byType(Garage), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Badges · premier départ et sélection vide, texte agrandi', (
    t,
  ) async {
    final key = await render(
      t,
      _Fake({..._data(), 'bikes': [], 'records': [], 'companions': 0}),
      routes: const RiderAtlas(),
      initialTab: RiderTab.badges,
      width: 320,
      scale: 1.8,
    );
    expect(find.text('Niveau 1'), findsOneWidget);
    expect(find.text('0 sur 65 débloqués'), findsOneWidget);
    await t.tap(find.byTooltip('Filtrer par statut'));
    await t.pumpAndSettle();
    expect(find.text('À gagner'), findsOneWidget);
    final earned = find.ancestor(
      of: find.text('Obtenus'),
      matching: find.bySubtype<CheckedPopupMenuItem<Object?>>(),
    );
    await t.tap(earned);
    await t.pumpAndSettle();
    expect(
      find.text('Aucun badge obtenu dans cette sélection.'),
      findsOneWidget,
    );
    await capture(t, key, 'badges-vide');
    await t.ensureVisible(find.text('Voir tous les badges'));
    await t.pumpAndSettle();
    await t.tap(find.text('Voir tous les badges'));
    await t.pumpAndSettle();
    final first = find.byKey(const ValueKey('badge-Premiers tours'));
    await t.ensureVisible(first);
    await t.pumpAndSettle();
    await t.tap(first);
    await t.pumpAndSettle();
    await capture(t, key, 'badge-etroit');
    await t.ensureVisible(find.text('Ouvrir le carnet'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ouvrir le carnet'));
    await t.pumpAndSettle();
    expect(find.byType(Achievements), findsNothing);
    expect(t.takeException(), isNull);
  });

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
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(source.changes.last, {
        'action': 'assign',
        'journey': 3,
        'bike': null,
      });
      expect(Logbook.fromJson(source.data).distance(7), 123819);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Modifier une fiche, annuler un archivage et changer de moto', (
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
    await tap(find.text('Archiver la moto'));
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

  test(
    'Une fiche partielle ne réutilise jamais l’autonomie de la moto précédente',
    () {
      final bike = Bike.fromJson({
        'id': 42,
        'active': true,
        'spec': {'brand': 'Honda', 'model': 'CB500F'},
      });
      expect(bike.range, isNull);
      expect(bike.details, isEmpty);
      expect(bike.archived, isFalse);
      final old = fuelForBike(Logbook.fromJson(_data()).active, {
        'avoid': true,
      })!;
      old['reading'] = {'limit': 26000};
      final prefs = fuelForBike(bike, old)!;
      for (final k in ['fuel', 'liters', 'consumption', 'reading']) {
        expect(prefs.containsKey(k), isFalse);
      }
      expect(jsonDecode(prefs['garage']).first, 42);
      expect(prefs['bike'], {
        'name': bike.title,
        'needsConsumption': true,
        'needsFuel': true,
      });
      expect(fuelForBike(null, prefs), {'avoid': true});
    },
  );

  testWidgets('Marque et modèle suffisent à enregistrer une moto', (
    tester,
  ) async {
    final source = _Fake(_data()..['bikes'] = []);
    await render(tester, source, initialTab: RiderTab.garage, width: 340);
    await tester.tap(find.text('Ajouter une moto'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tankDl')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('brand')), ' Honda ');
    await tester.enterText(find.byKey(const ValueKey('model')), 'CB500F');
    final submit = find.text('Enregistrer');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(source.changes.single, {
      'action': 'save',
      'spec': {'brand': 'Honda', 'model': 'CB500F'},
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'L’archivage conserve les trajets et la restauration ne réactive pas la moto',
    (tester) async {
      final data = _data();
      data['bikes'] = [
        {
          'id': 7,
          'active': true,
          'spec': {'brand': 'Honda', 'model': 'CB500F'},
        },
      ];
      final source = _Fake(data);
      await render(tester, source, initialTab: RiderTab.garage, width: 340);
      Future<void> tap(Finder control) async {
        await tester.ensureVisible(control);
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      expect(find.text('Renseigner l’autonomie'), findsOneWidget);
      expect(find.textContaining('Autonomie théorique'), findsNothing);
      await tap(find.byTooltip('Gérer Honda CB500F'));
      await tap(find.text('Archiver la moto'));
      await tap(find.text('Archiver'));
      expect(source.changes.single, {'action': 'archive', 'bike': 7});
      final archived = Logbook.fromJson(data);
      expect(archived.available, isEmpty);
      expect(archived.distance(7), 123819);
      expect(find.text('Motos archivées'), findsOneWidget);
      expect(find.text('Entretien'), findsOneWidget);
      await tap(find.text('Restaurer'));
      expect(source.changes.last, {'action': 'restore', 'bike': 7});
      expect(Logbook.fromJson(data).active, isNull);
      expect(find.text('Utiliser cette moto'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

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
    expect(find.text('Champ requis'), findsNWidgets(2));
    final details = find.text('Caractéristiques facultatives');
    await tester.ensureVisible(details);
    await tester.tap(details);
    await tester.pumpAndSettle();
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
