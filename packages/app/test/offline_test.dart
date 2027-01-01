import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart' as gps;
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/trip/trip.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/entry.dart' show OfflineLink;
import 'package:provider/provider.dart' show ListenableProvider;
import 'package:hollybike/offline/offline_page.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/offline/tiles.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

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
      updatedAt: DateTime(2027, 5, 12, 14),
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
  TripPlan? trip;
  final fetchedRoutes = <String>[];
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
      fetchedRoutes.add(uri.path);
      final geometry = {
        'type': 'LineString',
        'coordinates': lines[int.parse(uri.pathSegments.first)],
      };
      return Uint8List.fromList(
        utf8.encode(
          jsonEncode(
            trip == null
                ? geometry
                : {
                    'type': 'Feature',
                    'geometry': geometry,
                    'properties': {
                      'roadbook': {
                        'version': 1,
                        'doc': {
                          'stops': [
                            for (final stop in ['Départ', 'Arrivée'])
                              {'name': stop, 'kind': 'via', 'pause': 0},
                          ],
                        },
                        'sections': [
                          {'end': 2, 'seconds': 3600},
                        ],
                      },
                    },
                  },
          ),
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
      final d = _event();
      return jsonDecode(
        jsonEncode(
          trip == null
              ? d
              : d.copyWith(
                  event: d.event.copyWith(endDate: DateTime(2027, 5, 18, 19)),
                ),
        ),
      ) as Json;
    }
    if (path.endsWith('/trip') && network) return trip!.snapshot(null);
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
  test(
    'La pause sauvegarde le dernier point avant de libérer le compte',
    () async {
      final log = await Recording.begin(dir, 4, 19, 71, 'Tour du lac');
      library.recordings.add(log);
      await library.resumeLocal(log);
      fake.stream.add(fix(0));
      expect(await library.pauseRecording(log), isTrue);
      expect(library.active, isNull);
      expect(log.pending, isFalse);
      library.dispose();
      library = fake.shelf(dir);
      await library.restore();
      final restored = library.recordings.single;
      expect(restored.fixes, hasLength(1));
      expect(restored.pending, isFalse);
      await library.resumeLocal(restored);
      expect(library.active, same(restored));
      expect(await library.pauseRecording(log), isFalse);
      expect(library.active, same(restored));
      expect(await library.pauseRecording(restored), isTrue);
    },
  );

  test('Le même profil peut reprendre après une nouvelle connexion, pas un autre compte', () async {
    Future<OfflineLibrary> login(String host, String device, int owner) async {
      final key = (host: host, deviceId: device, email: 'moto@example.invalid');
      final shelf = OfflineLibrary(
        session: key,
        api: fake.api,
        directory: () async => Directory('${dir.path}/${accountFolder(key)}'),
        live: () async => false,
      );
      addTearDown(shelf.dispose);
      await shelf.restore();
      expect(await shelf.bindProfile(owner), isTrue);
      return shelf;
    }

    final a = await login('club-a', 'first', 4);
    final log = await Recording.begin(
      a.root,
      4,
      19,
      71,
      'Tour du lac',
      shared: true,
    );
    a.recordings.add(log);
    await log.append(fix(0));
    expect(await a.rememberPause(log), isTrue);
    expect((await login('club-a', 'second', 8)).recordings, isEmpty);
    expect((await login('club-b', 'third', 4)).recordings, isEmpty);
    final back = await login('club-a', 'new', 4);
    expect(back.pausedClub?.name, 'Tour du lac');
    expect(back.pausedClub?.fixes, log.fixes);
    expect(back.pausedClub?.pending, isFalse);
    expect(back.active, isNull);
    expect(await log.file.exists(), isFalse);
  });

  Future<Pack> prepare() async {
    await library.download(19);
    expect(library.packs[19], isNotNull, reason: library.message);
    return library.packs[19]!;
  }

  void weekend() {
    fake.trip = TripPlan(
      revision: 3,
      self: 4,
      manager: false,
      members: const {'a': 'Léa', 'b': 'Jules'},
      days: [
        for (final i in [0, 1, 2])
          TripDay(
            date: '2027-05-${16 + i}',
            title: 'Jour ${i + 1}',
            start: DateTime(2027, 5, 16 + i, 9),
            finish: DateTime(2027, 5, 16 + i, 18),
            steps: i == 2 ? [] : [70 + i],
            bookings: [Booking('stay', 'Auberge $i')],
            rooms: [
              Room('Chambre $i', [i == 0 ? 'a' : 'b']),
            ],
          ),
      ],
    );
  }

  Future<void> waitForAtlas(WidgetTester tester) async {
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
    await tester.pumpAndSettle();
  }

  testWidgets(
    'La progression et l’annulation restent visibles après un défilement',
    (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 565);
      addTearDown(tester.view.reset);
      final gate = Completer<Map<String, dynamic>>();
      final shelf =
          OfflineLibrary(
              api: (_, [payload]) => gate.future,
              live: () async => false,
              directory: () async => dir,
            )
            ..root = dir
            ..ready = true;
      addTearDown(shelf.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 565),
              textScaler: TextScaler.linear(1.9),
            ),
            child: OfflinePage(library: shelf, event: 19),
          ),
        ),
      );
      final start = find.text('Télécharger la sortie');
      await tester.scrollUntilVisible(
        start,
        190,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(start);
      await tester.pumpAndSettle();
      final cancel = find.byTooltip('Annuler le téléchargement');
      expect(cancel.hitTestable(), findsOneWidget);
      await tester.tap(cancel);
      gate.completeError(const SocketException('off'));
      for (var i = 0; i < 30 && shelf.downloading != null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Téléchargement annulé.').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (width, scale) in [(390.0, 1.0), (320.0, 1.9)]) {
    testWidgets('Une copie, sa date et le choix d’étape sans réseau · $width', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final pack = await tester.runAsync(prepare);
      pack!.data['bytes'] = 36500;
      pack.data['saved'] = fake.time;
      library.message = null;
      fake.network = false;
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: HollyTheme.club(Brightness.dark, {
            'accent': '#61d6c6',
            'action': '#ffb261',
          }),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: RepaintBoundary(key: key, child: child),
          ),
          initialRoute: '/downloads',
          routes: {'/downloads': (_) => DownloadsPage(library: library)},
          home: const SizedBox(),
        ),
      );
      await tester.pumpAndSettle();
      final suffix = width == 390 ? '' : '-etroit';
      expect(find.textContaining('36,5 ko'), findsOneWidget);
      expect(find.textContaining('Copie du'), findsOneWidget);
      await capture(tester, key, 'sorties-hors-ligne$suffix');
      await tester.tap(find.text('Traversée de la Chartreuse'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await waitForAtlas(tester);
      await capture(tester, key, 'copie-hors-ligne$suffix');
      expect(find.text('Actualiser la copie'), findsOneWidget);
      final stage = find.textContaining('Itinéraire ·');
      await tester.ensureVisible(stage);
      await tester.pumpAndSettle();
      await waitForAtlas(tester);
      if (width == 390) {
        expect(
          find.text('Guidage hors connexion').hitTestable(),
          findsOneWidget,
        );
        expect(
          find.text('Enregistrer mon trajet').hitTestable(),
          findsOneWidget,
        );
      }
      await capture(tester, key, 'ride-hors-ligne$suffix');
      await tester.tap(find.text('1 · Le Granier'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 · Les Bauges'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await waitForAtlas(tester);
      expect(find.text('Arrivée · Annecy'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Le programme complet ouvre le tracé de la journée choisie sans réseau',
    (tester) async {
      weekend();
      await tester.runAsync(prepare);
      fake.network = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: OfflinePage(library: library, event: 19),
        ),
      );
      await waitForAtlas(tester);
      final second = find.text('Les Bauges');
      await tester.scrollUntilVisible(
        second,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(second);
      await tester.pump();
      await waitForAtlas(tester);
      expect(find.text('Arrivée · Annecy'), findsOneWidget);
      expect(find.text('09:00'), findsOneWidget);
    },
  );

  testWidgets('Retrouver une chambre depuis les téléchargements sans réseau', (
    tester,
  ) async {
    weekend();
    await tester.runAsync(() => library.download(19, day: '2027-05-17'));
    fake.network = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        home: ListenableProvider<OfflineLibrary?>.value(
          value: library,
          child: const Scaffold(body: OfflineLink(event: 19)),
        ),
      ),
    );
    expect(find.text('1 journée sur ce téléphone'), findsOneWidget);
    expect(find.text('Télécharger la sortie'), findsNothing);
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        home: DownloadsPage(library: library),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Traversée de la Chartreuse · Jour 2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await waitForAtlas(tester);
    await tester.scrollUntilVisible(
      find.text('Chambre 1 · Jules'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ma chambre'), findsOneWidget);
    expect(find.text('Auberge 0'), findsNothing);
    expect(find.text('Auberge 1'), findsOneWidget);
  });

  test('Les copies du voyage et des journées coexistent après redémarrage sans réseau', () async {
    weekend();
    final whole = await prepare();
    expect(whole.trip!.days, hasLength(3));
    expect(whole.steps.first['offset'], 15 * 60);
    expect(whole.steps.last['offset'], 24 * 3600 + 15 * 60);
    fake.fetchedRoutes.clear();
    await library.download(19, day: '2027-05-17');
    expect(fake.fetchedRoutes, ['/1']);
    final saturday = library.copyOf(19, '2027-05-17')!;
    expect(saturday.date, DateTime(2027, 5, 17, 9));
    expect(saturday.steps.single['id'], 71);
    expect(saturday.steps.single['offset'], 0);
    final current = EventDetails.fromJson(await fake.api('/events/19/details'));
    expect(saturday.stale(current), isFalse);
    final revised = await fake.api('/events/19/details');
    final changed = (revised['journey_steps'] as List).singleWhere(
      (s) => s['id'] == 71,
    );
    changed['workshop_version'] = 2;
    final updated = EventDetails.fromJson(revised);
    final republished = updated.journeySteps.firstWhere((s) => s.id == 71);
    expect(republished.toJson()['workshop_version'], 2);
    expect(saturday.stale(updated), isTrue);
    expect(saturday.steps.single['edition'], 1);
    expect(saturday.stale(current), isFalse);
    expect(
      saturday.stale(
        current.copyWith(
          event: current.event.copyWith(updatedAt: DateTime(2027, 5, 14)),
        ),
      ),
      isTrue,
    );
    expect(
      saturday.stale(
        current.copyWith(journeySteps: [current.journeySteps.first]),
      ),
      isTrue,
    );
    expect(library.outdatedTrip(saturday), isFalse);
    fake.trip = TripPlan.fromJson({
      ...fake.trip!.snapshot(null),
      'revision': 4,
    });
    await library.tripFor(current);
    expect(library.outdatedTrip(saturday), isTrue);
    expect(library.outdatedTrip(whole), isTrue);
    expect(saturday.trip!.days.single.bookings.single.name, 'Auberge 1');
    expect(saturday.trip!.members.keys, ['b']);
    await library.download(19, day: '2027-05-16');
    await library.download(19, day: '2027-05-18');
    expect(library.copyOf(19, '2027-05-18')!.rest, isTrue);
    expect(fake.fetchedRoutes, ['/1', '/0']);
    fake.network = false;
    await library.download(19, day: '2027-05-17');
    expect(library.copyOf(19, '2027-05-17')!.dir.path, saturday.dir.path);
    library.dispose();
    library = fake.shelf(dir);
    await library.restore();
    expect(library.dayPacks, hasLength(3));
    expect(
      p.normalize(library.packs[19]!.dir.path),
      p.normalize(whole.dir.path),
    );
    expect(await library.copyOf(19, '2027-05-17')!.lines(0), isNotEmpty);
    await library.remove(library.copyOf(19, '2027-05-16')!);
    expect(library.dayPacks, hasLength(2));
    expect(library.copyOf(19, '2027-05-17'), isNotNull);
    expect(library.packs[19], isNotNull);
  });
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
    expect(p.normalize(resumed.file.path), p.normalize(r.file.path));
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
    final tile = (saved.map['files'] as Json).keys.firstWhere(
      (k) => k.startsWith('v-10-'),
    );
    await File('${saved.dir.path}/$tile').delete();
    final partial = (await Pack.open(saved.dir))!;
    expect(partial.map['vector'], 9);
    expect(partial.map['files'], isNot(contains(tile)));
    expect(partial.stations, isNotEmpty);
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
      await library.remove(p);
      expect(library.packs[19], isNotNull);
      fake.stream.add(fix(0));
      fake.stream.add(fix(0));
      fake.stream.add(fix(5));
      await library.finish(r);
      expect(r.fixes, hasLength(2));
      expect(library.recordings.single.pending, true);
      await library.remove(p);
      expect(library.packs[19], isNull);
      expect(await library.recordings.single.file.exists(), isTrue);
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
