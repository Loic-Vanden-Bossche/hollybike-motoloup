import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart' as gps;
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/offline_page.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/offline/tiles.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const _start = Position(
  latitude: 45.56,
  longitude: 5.92,
  altitude: 300,
  placeName: 'Place des Éléphants',
  placeType: 'unknown',
  cityName: 'Chambéry',
  countryName: 'France',
  countyName: null,
  stateName: null,
);
EventDetails _event() {
  final empty = EventDetails.empty();
  return empty.copyWith(
    event: empty.event.copyWith(
      id: 19,
      name: 'Traversée de la Chartreuse',
      description: 'Plein fait, départ groupé à 9 h. Pause au col du Granier.',
      startDate: DateTime(2027, 5, 16, 8, 45),
      owner: empty.event.owner.copyWith(id: 1, username: 'Léa Martin'),
    ),
    callerParticipation: EventCallerParticipation(
      userId: 4,
      isImagesPublic: false,
      role: EventRole.member,
      joinedDateTime: DateTime(2026),
      journey: null,
      hasRecordedPositions: false,
    ),
    journeySteps: [
      for (final i in [0, 1])
        EventJourneyStep(
          id: 70 + i,
          journeyId: 22 + i,
          name: i == 0 ? 'Le Granier' : 'Les Bauges',
          position: i + 1,
          isCurrent: i == 0,
          journey: MinimalJourney(
            id: 22 + i,
            file: 'https://demo.invalid/$i?expires=secret',
            start: _start,
            end: _start.copyWith(
              placeName: null,
              cityName: i == 0 ? 'Grenoble' : 'Annecy',
            ),
            destination: null,
            totalDistance: i == 0 ? 65376 : 58443,
            minElevation: null,
            maxElevation: null,
            totalElevationGain: null,
            totalElevationLoss: null,
          ),
        ),
    ],
  );
}

class _Fake {
  var network = true, drop = false, live = false;
  int posted = 0, parallel = 0, peak = 0;
  List lines = [
    [
      [5.92, 45.55],
      [5.91, 45.48],
      [5.75, 45.2],
    ],
    [
      [5.93, 45.55],
      [6.06, 45.68],
      [6.13, 45.89],
    ],
  ];
  final stream = StreamController<gps.Position>.broadcast(sync: true);
  final time = DateTime(2026, 12, 18, 16, 30).millisecondsSinceEpoch;
  Future<Uint8List> fetch(Uri uri, int limit) async {
    if (!network) throw const SocketException('off');
    if (uri.host == 'demo.invalid') {
      return Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'type': 'LineString',
            'coordinates': lines[int.parse(uri.pathSegments.first)],
          }),
        ),
      );
    }
    if (uri.path == '/planet') {
      return Uint8List.fromList(
        utf8.encode(
          '{"tiles":["https://tiles.openfreemap.org/planet/20261214_190122_pt/{z}/{x}/{y}.pbf"]}',
        ),
      );
    }
    parallel++;
    if (parallel > peak) peak = parallel;
    await Future<void>.delayed(Duration.zero);
    parallel--;
    if (drop) throw const SocketException('off');
    return Uint8List.fromList([
      uri.path.endsWith('.png') ? 137 : 26,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
      33,
      68,
    ]);
  }

  Future<Json> api(String path, [Object? payload]) async {
    if (path == '/events/19/details') {
      return jsonDecode(jsonEncode(_event())) as Json;
    }
    if (path.endsWith('/recordings')) posted++;
    if (!network) throw const SocketException('off');
    if (path.endsWith('/recordings')) {
      final log = jsonDecode(payload as String);
      expect(log['owner'], 4);
      expect(log['step'], 71);
      expect(log['points'], hasLength(2));
      return {
        'journey': 82,
        'digest': sha256.convert(utf8.encode(payload)).toString(),
      };
    }
    if (path.endsWith('/group')) {
      return {
        'self': 4,
        'phase': 'Scheduled',
        'start': time,
        'now': time,
        'members': [
          for (final (i, name) in [
            'Léa Martin',
            'Jules Perrin',
            'Emma Blanc',
            'Nora Aubry',
          ].indexed)
            {
              'id': i + 1,
              'name': name,
              'organizer': i == 0,
              'duty': i == 0
                  ? 'lead'
                  : i == 3
                  ? 'sweep'
                  : 'rider',
              'pace': 'steady',
              'attendance': 'here',
              'signal': 'mechanical',
            },
        ],
      };
    }
    if (path.endsWith('/stations')) {
      return {
        'fetchedAt': time,
        'stations': [
          for (final (i, name) in [
            'TotalEnergies Access',
            'Intermarché',
            'Esso',
          ].indexed)
            {
              'id': i,
              'brand': name,
              'point': [5.917, 45.48],
              'ville': ['Chambéry', 'Les Marches', 'Grenoble'][i],
              'adresse': '${i + 1} avenue des Alpes',
              'fuels': {
                'SP98': {'price': 1.789 + i * .02, 'updated': time},
                'E10': {'price': 1.705, 'updated': time},
              },
            },
        ],
      };
    }
    throw StateError(path);
  }

  OfflineLibrary shelf(Directory root) => OfflineLibrary(
    api: api,
    directory: () async => root,
    live: () async => live,
    gps: () async => stream.stream,
    fetch: fetch,
  );
}

gps.Position fix(int offset) => gps.Position(
  timestamp: DateTime.now().subtract(Duration(seconds: 20 - offset)),
  longitude: 5.93 + offset / 1000,
  latitude: 45.55,
  altitude: 315,
  accuracy: 4,
  altitudeAccuracy: 1,
  heading: 1,
  headingAccuracy: 1,
  speed: 13,
  speedAccuracy: 1,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late Directory dir;
  late _Fake fake;
  late OfflineLibrary library;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('hollybike_offline_');
    fake = _Fake();
    final tracks = Platform.environment['RIDER_TRACK_DEMO'];
    if (tracks != null) {
      fake.lines = jsonDecode(await File(tracks).readAsString());
    }
    library = fake.shelf(dir);
    await library.restore();
  });
  tearDown(() async {
    if (!library.closed) library.dispose();
    await fake.stream.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });
  Future<Pack> prepare() async {
    await library.download(19);
    expect(library.packs[19], isNotNull, reason: library.message);
    return library.packs[19]!;
  }

  test('service GPS interrompu, reprise sans réseau, la moto et l’étape restent celles du départ', () async {
    const key = (host: 'https://demo.invalid', email: 'a', deviceId: 'aa');
    final pref = 'fuel.${key.host}.4';
    String bike(int id) => jsonEncode({
      'garage': jsonEncode([id, 'Moto $id']),
    });
    SharedPreferences.setMockInitialValues({pref: bike(37)});
    library.dispose();
    OfflineLibrary reopen() => OfflineLibrary(
      api: fake.api,
      directory: () async => dir,
      live: () async => fake.live,
      gps: () async => fake.stream.stream,
      session: key,
    );
    library = reopen();
    await library.restore();
    final d = _event().copyWith(
      currentStepId: 71,
      currentJourney: _event().journeySteps.last.journey,
    );
    final r = await library.prepareLive(d);
    await r.append(fix(0));
    fake.network = false;
    library.dispose();
    await (await SharedPreferences.getInstance()).setString(pref, bike(38));
    library = reopen();
    await library.restore();
    final resumed = await library.prepareLive(d);
    expect(resumed.file.path, r.file.path);
    expect(resumed.meta['revision'], d.event.updatedAt.millisecondsSinceEpoch);
    await expectLater(
      library.prepareLive(d.copyWith(currentStepId: 72)),
      throwsStateError,
    );
    expect(library.sharedDraft(19), same(resumed));
    expect(library.packs, isEmpty);
    await library.resumeLocal(resumed);
    expect(library.active, same(resumed));
    fake.stream.add(fix(5));
    await library.finish(resumed);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final ready = library.recordings.single;
    expect(ready.pending, isTrue);
    expect(jsonDecode(ready.body), containsPair('bike', 37));
    expect(jsonDecode(ready.body), containsPair('shared', true));
    expect(ready.step, 71);
    expect(ready.gpx, contains('<trkpt'));
    fake.network = true;
    await library.sync(manual: true);
    expect(library.completed, contains((19, 71)));
    expect(library.recordings, isEmpty);
  });

  test('Dossiers privés et corridor sans pont entre deux tracés', () {
    const a = (host: 'https://demo.invalid', email: 'a', deviceId: 'a');
    const b = (host: 'https://demo.invalid', email: 'b', deviceId: 'b');
    expect(accountFolder(a), isNot(accountFolder(b)));
    final keys = corridor([
      [
        [179.95, 0],
        [-179.95, 0],
      ],
    ], 12);
    expect(keys.length, lessThan(10));
    final tracks = readTrack(
      Uint8List.fromList(
        utf8.encode(
          '{"type":"MultiLineString","coordinates":[[[1,2],[3,4]],[[6,7],[8,9]]]}',
        ),
      ),
    );
    expect(tracks, hasLength(2));
    expect(tracks.last.first[2], 0);
  });
  test('Copie atomique, redémarrage sans réseau, groupe minimal, prix et invalidation des fichiers manquants', () async {
    final p = await prepare();
    expect(p.complete, true);
    expect(fake.peak, lessThanOrEqualTo(4));
    expect(p.steps, hasLength(2));
    expect(await p.tile('../pack.json'), isNull);
    expect(await p.tile('f-b-0'), isNotNull);
    final raw = await File('${p.dir.path}/pack.json').readAsString();
    expect(raw, isNot(contains('secret')));
    expect(raw, isNot(contains('mechanical')));
    fake.drop = true;
    await library.download(19);
    expect(library.packs[19]!.dir.path, p.dir.path);
    fake.network = false;
    library.dispose();
    library = fake.shelf(dir);
    await library.restore();
    final saved = library.packs[19]!;
    expect(saved.stations.first['fuels']['SP98']['price'], 1.789);
    expect(saved.people.last['role'], 'Serre-file');
    expect((await saved.lines(1)).first.length, greaterThan(1));
    await File('${saved.dir.path}/step-0').delete();
    expect((await Pack.open(saved.dir))!.complete, false);
    await library.remove(saved);
    expect(await saved.dir.exists(), false);
  });
  test(
    'Annuler une actualisation conserve la copie et nettoie le téléchargement',
    () async {
      final p = await prepare();
      library.addListener(() {
        if (library.downloading != null && library.progress > .32) {
          library.cancel();
        }
      });
      await library.download(19);
      expect(library.packs[19]!.dir.path, p.dir.path);
      expect(library.message, contains('annulé'));
      expect(await dir.list().length, 1);
    },
  );

  test(
    'Reprendre un brouillon et refuser un reçu erroné sans perdre les points',
    () async {
      await prepare();
      final journal = await Recording.begin(dir, 4, 19, 71, 'Route du lac');
      await journal.append(fix(0));
      library.dispose();
      library = OfflineLibrary(
        directory: () async => dir,
        live: () async => false,
        gps: () async => fake.stream.stream,
        api: (path, [data]) async => {'journey': 5, 'digest': 'autre'},
      );
      await library.restore();
      final r = library.recordings.single;
      expect(r.pending, false);
      await library.resumeLocal(r);
      fake.stream.add(fix(6));
      await library.finish(r);
      expect(library.recordings.single.pending, true);
      expect(library.recordings.single.fixes, hasLength(2));
      expect(await library.recordings.single.file.exists(), isTrue);
    },
  );

  test(
    'GPS local, arrêt, coupure, réouverture et accusé de réception',
    () async {
      final p = await prepare();
      fake.live = true;
      await library.start(p, 1);
      expect(library.active, isNull);
      fake.live = false;
      fake.network = false;
      await library.start(p, 1);
      final r = library.active!;
      fake.stream.add(fix(0));
      fake.stream.add(fix(0));
      fake.stream.add(fix(5));
      await library.finish(r);
      expect(r.fixes, hasLength(2));
      expect(library.recordings.single.pending, true);
      await library.remove(p);
      expect(library.packs[19], isNotNull);
      library.dispose();
      library = fake.shelf(dir);
      await library.restore();
      expect(library.recordings.single.gpx, contains('<trkpt'));
      expect(library.recordings.single.step, 71);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      fake.network = true;
      await Future.wait([library.sync(), library.sync()]);
      expect(library.recordings, isEmpty);
      expect(library.completed, contains((19, 71)));
      expect(fake.posted, 3);
      library.dispose();
      library = fake.shelf(dir);
      await library.restore();
      expect(library.completed, contains((19, 71)));
      expect(library.recordings, isEmpty);
    },
  );
  test('Une écriture interrompue garde les points précédents, aucun brouillon envoyé', () async {
    final r = await Recording.begin(dir, 4, 19, 71, 'Route du col');
    await r.append(fix(0));
    await r.file.writeAsString('[123,', mode: FileMode.append);
    final restored = await Recording.read(r.file);
    expect(restored.fixes, hasLength(1));
    await restored.append(fix(5));
    expect((await Recording.read(r.file)).fixes, hasLength(2));
    await expectLater(restored.upload((s) async => {}), throwsStateError);
    final log = await restored.finish();
    await expectLater(
      log.upload((s) async => {'journey': 1, 'digest': 'autre'}),
      throwsFormatException,
    );
    expect(await log.file.exists(), true);
  });
  for (final (name, width, scale) in [
    ('night', 390.0, 1.0),
    ('day', 390.0, 1.0),
    ('narrow', 320.0, 1.8),
  ]) {
    testWidgets('Préparation → fiche → stations → groupe · $name', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 860);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: name == 'day' ? HollyTheme.light : HollyTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: OfflinePage(library: library, event: 19),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await capture(tester, key, 'prep-$name');
      await tester.runAsync(prepare);
      fake.network = false;
      await tester.pump();
      // Each filesystem operation completes on the real event loop, while
      // widget rebuilds run on the test clock.
      for (
        var i = 0;
        i < 30 && find.byType(LinearProgressIndicator).evaluate().isNotEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Traversée de la Chartreuse'), findsOneWidget);
      await capture(tester, key, 'offline-$name');
      Future<void> tap(String text) async {
        final finder = find.text(text);
        await tester.scrollUntilVisible(
          finder,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      // Simulate evicted tiles. The native fallback must need neither a WebView nor network.
      final vector = library.packs[19]!.map['vector'];
      library.packs[19]!.map['vector'] = 0;
      await tap('Ouvrir la carte');
      expect(find.textContaining('Tracé seul'), findsOneWidget);
      library.packs[19]!.map['vector'] = vector;
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap('Stations et prix');
      expect(find.textContaining('1,789'), findsOneWidget);
      await capture(tester, key, 'stations-$name');
      Navigator.pop(tester.element(find.textContaining('1,789')));
      await tester.pumpAndSettle();
      await tap('Mon groupe');
      expect(find.textContaining('Ouvreur'), findsOneWidget);
      await capture(tester, key, 'people-$name');
      expect(tester.takeException(), isNull);
    });
  }
}
