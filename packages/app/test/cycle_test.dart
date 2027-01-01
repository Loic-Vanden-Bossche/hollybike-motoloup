import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/cycling/cycle_gpx.dart';
import 'package:hollybike/cycling/cycle_motion.dart';
import 'package:hollybike/cycling/cycle_picker.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/cycling/cycle_routes.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_report.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';

const _session = (
  host: 'https://club.invalid',
  email: 'alex@example.invalid',
  deviceId: 'demo',
);
const _cycle = CycleProfile(
  activity: 'hybrid',
  name: 'Le voyageur',
  electric: true,
  assistance: 'eco',
  load: 6,
  charge: 75,
  batteryWh: 500,
);
const _gpx = '''<gpx xmlns="http://www.topografix.com/GPX/1/1">
<trk><trkseg><trkpt lat="47" lon="2"><ele>105</ele></trkpt>
<trkpt lat="47.01" lon="2"><ele>120</ele></trkpt></trkseg>
<trkseg><trkpt lat="44" lon="2"/><trkpt lat="44" lon="2.01"/></trkseg></trk>
<rte><rtept lat="44" lon="2"/><rtept lat="44" lon="2.05"/></rte></gpx>''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('hollybike-cycle-');
  });
  tearDown(() async => dir.delete(recursive: true));

  testWidgets(
    'garage edits stay in the list and only a charge entry updates its date',
    (t) async {
      final garage = CycleGarage(_session);
      final old = DateTime(2026, 6, 21, 12).millisecondsSinceEpoch;
      await garage.put(CycleProfile.fromJson({..._cycle.toJson(), 'at': old}));
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: HollyTheme.light,
            debugShowCheckedModeBanner: false,
            home: Builder(
              builder: (context) => Scaffold(
                body: FilledButton(
                  onPressed: () => chooseCycle(context, _session, manage: true),
                  child: const Text('Garage'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        final item = find.text(label).last;
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap('Garage');
      expect(find.text('Choisir'), findsNothing);
      expect(find.text('Vélo de location ou de prêt'), findsNothing);
      await capture(t, key, 'velo-garage');
      await tap('Modifier');
      await tap('Assistance');
      await tap('Normal');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap('Continuer la saisie');
      expect(find.text('Normal'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, 'Le lac');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap('Continuer la saisie');
      await tap('Enregistrer la fiche');
      expect(find.text('Mes vélos'), findsOneWidget);
      expect(find.text('Le lac'), findsOneWidget);
      expect((await garage.load()).single.at, old);
      await tap('Modifier');
      await t.enterText(
        find.byKey(const ValueKey('Charge actuelle (%)')),
        '80',
      );
      await tap('Enregistrer la fiche');
      final updated = (await garage.load()).single;
      expect(updated.charge, 80);
      expect(updated.at, isNot(old));
      t.view.physicalSize = const Size(320, 844);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      await tap('Ajouter un vélo');
      await t.enterText(find.byType(TextFormField).first, 'Ma balade');
      await t.enterText(find.byKey(const ValueKey('leisure')), '12,5');
      await tap('Enregistrer la fiche');
      expect(find.textContaining('12,5 km/h'), findsOneWidget);
      await tap('Ajouter un vélo');
      await t.enterText(find.byType(TextFormField).first, 'Ma balade');
      await tap('Enregistrer la fiche');
      expect(
        find.textContaining('Une fiche porte déjà ce nom'),
        findsOneWidget,
      );
      expect((await garage.load()).first.kph, 12.5);
    },
  );

  test('Private profiles are isolated, reuse no walking intervals and adjust the estimated range', () async {
    final garage = CycleGarage(_session);
    await garage.put(_cycle.withIntervals([(from: 1, to: 10, mode: 'walk')]));
    final stored = (await garage.load()).single;
    expect(stored.toJson(), _cycle.toJson());
    expect(
      await CycleGarage((
        host: _session.host,
        email: 'zoe@example.invalid',
        deviceId: 'demo',
      )).load(),
      isEmpty,
    );
    expect(
      stored.range(distanceKm: 30, climb: 500)!.high,
      lessThan(stored.range()!.high),
    );
    expect(
      const CycleProfile(activity: 'road', electric: true).range(),
      isNull,
    );
    expect(CycleProfile.read({'activity': 'moto'}), isNull);
    for (final activity in cycleLabels.keys) {
      final profile = CycleProfile.read({'activity': activity})!;
      expect(CycleProfile.fromJson(profile.toJson()).kph, profile.kph);
    }
    await garage.remove(stored);
    expect(await garage.load(), isEmpty);
  });

  test(
    'A GPX keeps disjoint segments, altitude gaps and local activity in replay',
    () async {
      final parts = parseCycleGpx(_gpx, _cycle);
      expect(parts.map((p) => p.path.length), [2, 2, 2]);
      expect(parts.first.meters, closeTo(1112, 2));
      expect(parts.first.heights, [105, 120]);
      expect(parts[1].heights, [null, null]);
      expect(cycleGain(parts.first), 15);
      expect(cycleGain(parts[1]), isNull);
      final cache = PrivateGpx(() async => dir);
      await cache.save(parts.first);
      final saved = (await cache.saved())!;
      expect(saved.cycle!.name, _cycle.name);
      final properties = jsonDecode(saved.route)['properties'];
      expect(properties['activity'], _cycle.activity);
      expect(properties['kph'], _cycle.kph);
      expect(properties['elevations'], [105, 120]);
      expect(properties.containsKey('name'), false);
      await cache.remove();
      expect(await cache.saved(), isNull);
      for (final text in [
        '<gpx/>',
        _gpx.replaceFirst('lat="47"', 'lat="100"'),
        '<!DOCTYPE gpx>$_gpx',
      ]) {
        expect(() => parseCycleGpx(text, _cycle), throwsFormatException);
      }
    },
  );

  test('Incomplete bike variants never switch back to car routing', () async {
    const cycle = CycleProfile(
      activity: 'gravel',
      technical: 'moderate',
      trailPercent: 60,
    );
    const stops = <Point>[
      [2, 47],
      [2.01, 47],
      [2.01, 47.01],
    ];
    final requests = <Map<String, dynamic>>[];
    final routes = await cycleRoutes(
      (query) async {
        requests.add(query);
        return {
          'shape': [query['start'], query['end']],
          'meters': 1000,
          'seconds': 225,
          if (query['variant'] != 'flat')
            'cycle': {
              'variant': query['variant'],
              'knownPercent': 90,
              'ascent': 30,
              'elevations': [30, 60],
              'terrain': [
                {'from': 0, 'to': 1, 'kind': 'trail', 'surface': 'ground'},
              ],
            },
        };
      },
      cycle,
      stops,
      'Tour du lac',
    );
    expect(routes.length, 2);
    expect(requests.map((q) => q['activity']), everyElement('gravel'));
    expect(requests.map((q) => q['technical']), everyElement('moderate'));
    expect(requests.map((q) => q['trailPercent']), everyElement(60));
    expect(routes.first.path, stops);
    expect(cycleGain(routes.first), 60);
    expect(routes.first.analysis!['terrain'].last['to'], 2);
    await expectLater(
      cycleRoutes((_) async => {}, cycle, stops, 'Essai'),
      throwsFormatException,
    );
  });

  Future<SoloRide> recordedRide(List<List<int>> fixes) async {
    await File('${dir.path}/ride.json').writeAsString(
      jsonEncode({
        'id': fixes.first.first * 1000,
        'name': 'Le col',
        'owner': 7,
        'saved': true,
        'mode': 'free',
        'bike': 42,
        'meters': 90,
        'seconds': 90,
        'ascent': 9,
        'breaks': [],
      }),
    );
    final track = File('${dir.path}/track.open');
    await track.writeAsString(
      '{"personal":true,"name":"Le col"}\n${fixes.map(jsonEncode).join('\n')}\n',
    );
    final ride = await SoloRide.read(dir);
    await ride.approveImport();
    await ride.correct(_cycle);
    return ride;
  }

  testWidgets(
    'a portion is limited to the track, rounds to a GPS fix and spans the new year',
    (t) async {
      final start = DateTime(2026, 12, 31, 23, 59, 40).millisecondsSinceEpoch;
      final ride = (await t.runAsync(
        () => recordedRide([
          for (int i = 0; i <= 36; i++)
            [
              start + i * 10000,
              601200 + i * 38,
              4503400 + (i * 15 + math.sin(i / 2) * 45).round(),
              1000 + i,
              40,
              110,
            ],
        ]),
      ))!;
      final report = (await t.runAsync(() => SoloReport.load(ride)))!;
      final library = OfflineLibrary(
        api: (path, [data]) async =>
            throw StateError('Unexpected network request'),
        live: () async => false,
        directory: () async => dir,
        session: _session,
      );
      addTearDown(library.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      final key = GlobalKey();
      await t.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: HollyTheme.dark,
          builder: (_, child) => RepaintBoundary(key: key, child: child),
          home: CycleMotion(ride: ride, report: report, library: library),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        final item = find.text(label).first;
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap('Corriger une portion');
      await tap('31/12 23:59:40');
      await t.enterText(find.byType(TextFormField), '01/01 00:05:40');
      await tap('Appliquer');
      expect(find.text('Indiquez un horaire dans la portion.'), findsOneWidget);
      await t.enterText(find.byType(TextFormField), '01/01 00:00:11');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.text('01/01 00:00:10'), findsOneWidget);
      await capture(t, key, 'velo-portion');
    },
  );

  test('Slow pedaling, pushing and carrying exclude gaps. Corrections preserve original fixes and resist late acknowledgements', () async {
    final start = DateTime.utc(2026, 1, 1).millisecondsSinceEpoch;
    final fixes = [
      for (final s in [0, 10, 20, 30, 80, 90])
        [start + s * 1000, s, 0, 1000 + s, 40, 110],
    ];
    final ride = await recordedRide(fixes);
    expect(ride.bike, isNull);
    final before = await SoloReport.load(ride);
    expect(before.movement['moving'], 40);
    expect(before.movement['slow'], 40);
    expect(before.movement['unknown'], 50);
    final adjusted = _cycle.withIntervals([
      (from: start, to: start + 10000, mode: 'walk'),
      (from: start + 10000, to: start + 20000, mode: 'carry'),
    ]);
    await ride.correct(adjusted);
    await ride.acknowledge(1, null, remoteCycle: _cycle, pull: true);
    expect(ride.synced, isFalse);
    final reread = await SoloRide.read(dir);
    final after = await SoloReport.load(reread);
    expect(after.movement['pedal'], 20);
    expect(after.movement['walk'], 10);
    expect(after.movement['carry'], 10);
    final data = jsonDecode(await reread.privatePayload())['ride'];
    expect(data['bike'], 0);
    expect(data['cycle'], adjusted.toJson());
    expect(data['fixes'], fixes);
    final restored = await SoloRide.restorePrivate(dir, 7, ride.id, 2, data);
    expect(restored.synced, isTrue);
    expect(restored.cycle!.walking, adjusted.walking);
    await restored.correct(null, motorcycle: 42);
    final moto = jsonDecode(await restored.privatePayload())['ride'];
    expect(moto['activity'], 'moto');
    expect(moto['bike'], 42);
    expect(moto['cycle'], isNull);
    expect(moto['fixes'], fixes);
  });

  testWidgets('A rider can choose a bike then resume a private GPX offline', (
    t,
  ) async {
    final route = parseCycleGpx(
      '<gpx><trk><trkseg>${List.generate(96, (i) {
        final a = 2 * math.pi * i / 95;
        return '<trkpt lat="${47 + .033 * math.sin(a) + .008 * math.cos(4 * a)}" lon="${2 + .056 * math.cos(a) + .015 * math.cos(3 * a)}"><ele>${(170 + 45 * math.sin(a) + 13 * math.cos(5 * a)).round()}</ele></trkpt>';
      }).join()}</trkseg></trk></gpx>',
      _cycle,
    ).single;
    final library = OfflineLibrary(
      api: (path, [data]) async =>
          throw StateError('Unexpected network request'),
      live: () async => false,
      directory: () async => dir,
      session: _session,
    );
    addTearDown(library.dispose);
    await t.runAsync(() async => PrivateGpx(library.directory).save(route));
    await CycleGarage(_session).put(_cycle);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: RepaintBoundary(key: key, child: child),
        ),
        home: SoloPage(library: library, owner: 7),
      ),
    );
    Future<void> tap(Finder item) async {
      await t.ensureVisible(item);
      await t.pump();
      await t.tap(item);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    }

    final saved = find.textContaining('Reprendre le GPX');
    for (int i = 0; i < 75 && saved.evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump();
    }
    expect(saved, findsOneWidget);
    await tap(find.text('Vélo'));
    await tap(find.byTooltip('Modifier Le voyageur'));
    expect(find.text('Charge actuelle (%)'), findsOneWidget);
    await capture(t, key, 'velo-profil');
    await tap(find.text('Enregistrer et choisir'));
    await t.pump(const Duration(milliseconds: 500));
    await tap(saved);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(CycleRoutes), findsOneWidget);
    await t.ensureVisible(find.byType(CycleRoutes));
    await t.pump(const Duration(milliseconds: 500));
    await capture(t, key, 'velo-gpx');
    await t.scrollUntilVisible(
      find.text('Suivre le tracé'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Suivre le tracé'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
