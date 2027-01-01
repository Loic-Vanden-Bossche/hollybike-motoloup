import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/offline/guide_pack.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/offline/rescue/coverage_card.dart';
import 'package:hollybike/offline/rescue/network.dart';
import 'package:hollybike/offline/rescue/road_graph.dart';
import 'package:hollybike/offline/rescue_space.dart';
import 'package:hollybike/offline/rescue/shortcuts.dart';
import 'package:hollybike/offline/rescue/rescue_tools.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'club_presets.dart';
import 'event/visual_helpers.dart';
import 'rescue_network_test.dart' hide main;

void main() {
  loadVisualFonts();
  final saved = DateTime(2026, 12, 8, 16, 30).millisecondsSinceEpoch;
  late Directory folder;
  late Pack pack;
  late OfflineLibrary library;
  setUpAll(() async {
    folder = await Directory.systemTemp.createTemp('hollybike-guide-');
    final dir = await Directory('${folder.path}/ride-77').create();
    pack = Pack(dir, {
      'owner': 1,
      'event': 77,
      'saved': saved,
      'map': {'files': <String, dynamic>{}, 'vector': 9},
      'steps': [
        {'name': 'Le col des Prés', 'lines': 1, 'id': 31, 'activity': 'moto'},
      ],
      'stations': [
        for (final point in [oppositeBank, detour])
          {
            'point': point.coordinates,
            'brand': point == detour ? 'Les Cimes' : 'Les Berges',
            'ville': 'Bauges',
            'fuels': {
              'SP98': {'price': 1.68, 'updated': saved},
            },
          },
      ],
    });
    final coords = [
      [6.011, 45.012, 0],
      [6.013, 45.012, 158],
      [6.013, 45.014, 380],
      [6.015, 45.012, 652],
      [6.016, 45.0122, 731],
      [6.0163, 45.0125, 780],
      [6.0166, 45.01254, 810],
      [6.0175, 45.0126, 882],
      [6.0176, 45.013, 926],
      [6.017, 45.01315, 982],
      [6.0166, 45.01335, 1025],
      [6.0164, 45.01355, 1056],
      [6.01645, 45.01368, 1071],
      [6.01665, 45.0137, 1087],
      [6.017, 45.01361, 1116],
      [6.018, 45.014, 1204],
    ];
    await File('${dir.path}/step-0').writeAsString(jsonEncode([coords]));
    final area = await RescueArea.forPack(pack);
    await RescueNetwork.download(
      pack,
      area,
      500,
      (path, [body]) async => roads(),
      free: () async => 200000000,
      current: () => true,
      progress: (_, _) {},
    );
    library = OfflineLibrary(
      api: (path, [data]) async => {},
      directory: () async => folder,
      live: () async => false,
    );
    library.packs[77] = pack;
  });
  tearDownAll(() async {
    library.dispose();
    await folder.delete(recursive: true);
  });
  test('only reliable stopped positions can add a verified return and keep the original plan', () async {
    final original = plan();
    final rider = GuideSession(original);
    final now = DateTime.now().millisecondsSinceEpoch;
    rider.accept(GuideFix(start, now, 31, 0, 0), now);
    expect(await localStops(pack, rider, 'SP98'), isEmpty);
    rider.accept(GuideFix(start, now + 1, 4, 0, 0), now + 1);
    expect(await localStops(pack, rider, 'Gazole'), isEmpty);
    final choices = await localStops(pack, rider, 'SP98');
    expect(choices.first.name, contains('Cimes'));
    expect(choices.last.route, isNull);
    final option = choices.first;
    expect(rider.followLocal(option.route!, option.target, now + 1), isTrue);
    expect(rider.original, same(original));
    rider.blocked.add('11/1/2');
    rider.accept(GuideFix(start, now + 500, 3, 0, 0), now + 500);
    expect(rider.connector, isNotNull);
    final restored = GuideSession.restore(rider.plan(), rider.checkpoint());
    expect(restored.blocked, equals(rider.blocked));
    expect(restored.local, isTrue);
    expect(restored.leaveLocal(now + 520), isTrue);
    expect(restored.connector, isNull);
    expect(GuideSession(original).blocked, isEmpty);
  });
  test('return by bicycle refuses a gap, pedestrian segment and wrong-way movement', () async {
    final graph = await RescueNetwork.open(pack);
    final points = [
      for (int i = 0; i <= 4; i++)
        [i * 5000, 601300 + i * 50, 4501200, 0, 20, 0],
    ];
    final bicycle = plan('road');
    expect(
      inspectReturn(graph!, bicycle, end, {}, points, {}).route,
      isNotNull,
    );
    expect(
      inspectReturn(graph, bicycle, end, {}, points, {3}).problem,
      contains('Rupture'),
    );
    for (final tags in [
      {'oneway': 'yes'},
      {'bicycle': 'dismount'},
    ]) {
      final data = roads(bypass: true);
      data['elements'][7]['tags'].addAll(tags);
      final network = RescueNetwork(
        graph.info,
        RoadGraph()..add(compactRoads(data)),
      );
      expect(
        inspectReturn(network, bicycle, end, {}, points, {}).route,
        isNull,
      );
    }
  });
  test(
    'simulated checks report independent gaps in the map and road network',
    () async {
      final area = await RescueArea.forPack(pack);
      final coverage = await testCoverage((area, pack.dir.path, <String>{}));
      expect(coverage.mapGaps, 1);
      expect(coverage.gaps, greaterThan(0));
      expect(coverage.samples, 3);
    },
  );
  test('verified deviation compares an immediate return and a shortcut with skipped stops', () async {
    final rider = GuideSession(
      GuideRoute.read({
        'points': [
          [...start.coordinates, 0],
          [...crossing.coordinates, 158],
          [...end.coordinates, 316],
        ],
        'schedule': [
          {'meters': 158, 'name': 'Fontaine', 'pause': 5},
          {'meters': 316, 'name': 'Col', 'kind': 'meeting'},
        ],
      }),
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    rider.accept(GuideFix(start, now - 17000, 5, 0, 0), now - 17000);
    for (final delta in [6000, 4000, 2000, 0]) {
      rider.accept(GuideFix(detour, now - delta, 4, 0, 0), now - delta);
    }
    expect(rider.deviated, isTrue);
    final choices = await localReturns(pack, rider);
    expect(choices.map((c) => c.name), ['Retour au tracé', 'Col']);
    expect(choices.first.skipped, isEmpty);
    expect(choices.last.skipped, ['Fontaine']);
    expect(choices.last.route, isNotNull);
    rider.accept(GuideFix(detour, now + 1, 34, 0, 0), now + 1);
    expect(await localReturns(pack, rider), isEmpty);
    expect(
      rider.followLocal(choices.last.route!, choices.last.target, now + 1),
      isFalse,
    );
  });
  Future<GlobalKey> show(
    WidgetTester t,
    Widget child, {
    bool compact = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = compact ? const Size(320, 640) : const Size(390, 844);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: compact
              ? HollyTheme.forClub(Brightness.light, presetClub('glacier'))
              : HollyTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(compact ? 2 : 1)),
            child: child!,
          ),
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            appBar: AppBar(title: const Text('Le col des Prés')),
            body: ListView(
              padding: const EdgeInsets.all(14),
              children: [child],
            ),
          ),
        ),
      ),
    );
    return key;
  }

  Future<void> settleIo(WidgetTester t, String label) async {
    for (int i = 0; i < 35 && find.text(label).evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 60));
    }
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text(label), findsOneWidget);
  }

  testWidgets(
    'Virage coverage card separates tracks, tiles, road graph and storage',
    (t) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(rescueDevice, (call) async => 1250000000);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(rescueDevice, null),
      );
      final key = await show(t, CoverageCard(pack: pack, library: library));
      await t.tap(find.text('Couverture hors connexion'));
      await settleIo(t, 'Tester la couverture');
      expect(find.text('Tracé'), findsOneWidget);
      await capture(t, key, 'cols-couverture');
      await t.ensureVisible(find.text('Tester la couverture'));
      await t.pumpAndSettle();
      await t.tap(find.text('Tester la couverture'));
      await settleIo(t, 'Voir les zones');
      await t.ensureVisible(find.text('Tester la couverture'));
      await t.pumpAndSettle();
      await capture(t, key, 'cols-largeur');
      await t.ensureVisible(find.text('Retirer les routes de calcul'));
      await t.pumpAndSettle();
      await t.tap(find.text('Retirer les routes de calcul'));
      await t.pumpAndSettle();
      expect(find.text('Retirer les routes de calcul ?'), findsOneWidget);
      await t.tap(find.text('Annuler'));
      await t.pumpAndSettle();
      expect(find.text('Voir les zones'), findsOneWidget);
      expect(await t.runAsync(() => RescueNetwork.file(pack).exists()), isTrue);
      final heading = find.text('Couverture hors connexion');
      await t.ensureVisible(heading);
      await t.pumpAndSettle();
      await t.tap(heading);
      await t.pumpAndSettle();
      expect(find.text('Voir les zones'), findsNothing);
      await t.tap(heading);
      await settleIo(t, 'Tester la couverture');
      expect(find.text('Voir les zones'), findsOneWidget);
      await t.ensureVisible(find.text('Voir les zones'));
      await t.pumpAndSettle();
      await t.tap(find.text('Voir les zones'));
      await t.pumpAndSettle();
      final gap = find.textContaining('Fond manquant').first;
      await t.ensureVisible(gap);
      await t.pumpAndSettle();
      await t.tap(gap);
      await t.pumpAndSettle();
      expect(find.text('Voir tout le parcours').hitTestable(), findsOneWidget);
    },
  );
  testWidgets('local detours stay in the stopped navigation sheet', (t) async {
    final rider = GuideSession(plan());
    final now = DateTime.now().millisecondsSinceEpoch;
    rider.accept(GuideFix(start, now, 4, 0, 0), now);
    final key = await show(
      t,
      RescueTools(
        saved: GuidePack(library, pack),
        session: rider,
        changed: () {},
        applied: () {},
      ),
    );
    expect(find.text('Recalcul local indisponible'), findsNothing);
    await settleIo(t, 'Pauses');
    await t.tap(find.text('Pauses'));
    await t.pumpAndSettle();
    expect(find.text('Conditions · Passage bloqué'), findsOneWidget);
    await capture(t, key, 'cols-pauses');
    await t.tap(find.text('Chercher sur ce téléphone'));
    await settleIo(t, 'Ajouter la pause');
    expect(find.text('PROPOSITIONS').hitTestable(), findsOneWidget);
    await t.ensureVisible(find.text('Ajouter la pause'));
    await t.pumpAndSettle();
    await capture(t, key, 'cols-detour');
  });

  testWidgets(
    'wide text on a compact phone keeps coverage and pause controls usable',
    (t) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(rescueDevice, (call) async => 1000);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(rescueDevice, null),
      );
      final key = await show(
        t,
        CoverageCard(pack: pack, library: library),
        compact: true,
      );
      await t.tap(find.text('Couverture hors connexion'));
      await settleIo(t, 'Tester la couverture');
      await t.ensureVisible(find.text('Tester la couverture'));
      await t.pumpAndSettle();
      expect(find.textContaining('Espace insuffisant.'), findsOneWidget);
      expect(
        t.widget<FilledButton>(find.byType(FilledButton).first).onPressed,
        isNull,
      );
      await capture(t, key, 'coverage-narrow');
      final now = DateTime.now().millisecondsSinceEpoch;
      final rider = GuideSession(plan())
        ..accept(GuideFix(start, now, 4, 0, 0), now);
      final stops = await show(
        t,
        RescueTools(
          saved: GuidePack(library, pack),
          session: rider,
          changed: () {},
          applied: () {},
        ),
        compact: true,
      );
      await settleIo(t, 'Pauses');
      await t.ensureVisible(find.text('Pauses'));
      await t.pumpAndSettle();
      await t.tap(find.text('Pauses'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Chercher sur ce téléphone'));
      await t.pumpAndSettle();
      expect(find.text('CARBURANT'), findsOneWidget);
      await capture(t, stops, 'stops-narrow');
      await t.ensureVisible(find.text('Fontaine'));
      await t.pumpAndSettle();
      await t.tap(find.text('Fontaine'));
      await t.pumpAndSettle();
      expect(find.text('CARBURANT'), findsNothing);
    },
  );
}
