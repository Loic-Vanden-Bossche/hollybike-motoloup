import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show FormData, InterceptorsWrapper, Response;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' as gps;
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/journey/screens/ride_mode.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/recording.dart' show personalRoot, Recording;
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/solo/club_copy.dart';
import 'package:hollybike/solo/solo_club.dart';
import 'package:hollybike/solo/solo_detail.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/solo/solo_trace.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user_journey/debrief/ride_debrief.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

class _Account extends Fake implements AuthPersistence {
  final session = AuthSession(
    host: 'https://demo.invalid',
    email: 'rider@example.invalid',
    deviceId: 'demo',
    token: '',
    refreshToken: '',
  );

  @override
  Future<AuthSession?> get currentSession async => session;
  @override
  Future<AuthSession?> find(SessionKey key) async => session;
  @override
  Future<AuthSession> fresh(AuthSession session) async => session;
}

class _Start extends gps.GeolocatorPlatform {
  int fixes = 0;
  @override
  Future<gps.Position> getCurrentPosition({
    gps.LocationSettings? locationSettings,
  }) async {
    fixes++;
    return gps.Position(
      longitude: 5.9,
      latitude: 45.55,
      timestamp: DateTime.now(),
      altitude: 300,
      accuracy: 5,
      altitudeAccuracy: 1,
      heading: 0,
      headingAccuracy: 1,
      speed: 0,
      speedAccuracy: 1,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late Directory root;
  late StreamController<gps.Position> positions;
  late OfflineLibrary library;
  late DateTime start;
  late bool live;
  final requests = <String>[];
  Future<void> restore() async {
    library = OfflineLibrary(
      api: (path, [body]) async {
        requests.add(path);
        throw StateError('Unexpected synchronization');
      },
      live: () async => live,
      directory: () async => root,
      gps: () async => positions.stream,
      bikeFor: (owner) async => 37,
    );
    await library.restore();
  }

  setUp(() async {
    requests.clear();
    root = await Directory.systemTemp.createTemp('hollybike-solo-');
    start = DateTime.now().subtract(const Duration(seconds: 90));
    live = false;
    positions = StreamController<gps.Position>.broadcast(sync: true);
    await restore();
  });
  tearDown(() async {
    library.dispose();
    await positions.close();
    await root.delete(recursive: true);
  });
  void fix(
    int offset, {
    double accuracy = 4,
    double speed = 13,
    int? location,
  }) => positions.add(
    gps.Position(
      longitude: 5.93 + (location ?? offset) / 10000,
      latitude: 45.55 + ((location ?? offset) % 8) / 20000,
      timestamp: start.add(Duration(seconds: offset)),
      altitude: 315 + offset.toDouble(),
      accuracy: accuracy,
      altitudeAccuracy: 1,
      heading: 1,
      headingAccuracy: 1,
      speed: speed,
      speedAccuracy: 1,
    ),
  );

  Future<SoloRide> record() async {
    await library.startPersonal(
      7,
      const SoloPlan.free(),
      'Balade en Chartreuse',
    );
    final r = library.personal!;
    fix(0);
    fix(2, accuracy: 333);
    fix(5);
    fix(10);
    await library.pausePersonal(r);
    return r;
  }

  test('only free rides open the personal dashboard without a route', () {
    final free = RideStage.personal('Balade libre');
    expect(free.display['personal'], isTrue);
    expect(free.display['free'], isTrue);
    expect(free.localGeoJson, isNull);
    expect(free.display.containsKey('stepId'), isFalse);
    final planned = RideStage.personal('Col', 'local track');
    expect(planned.display['personal'], isTrue);
    expect(planned.display.containsKey('free'), isFalse);
    expect(planned.display.toString(), isNot(contains('local track')));
  });

  test('Ride shows a bounded trail after the last pause or bad fix', () async {
    final ride = await record();
    expect(ride.recentTrail, ride.path);
    await library.resumePersonal(ride);
    expect(ride.recentTrail, isEmpty);
    fix(20);
    fix(25, accuracy: 80);
    fix(30);
    fix(35);
    await library.pausePersonal(ride);
    expect(ride.recentTrail, ride.path.sublist(ride.path.length - 2));
    final sample = ride.journal!.fixes.last;
    for (var i = 1; i <= 300; i++) {
      ride.journal!.fixes.add([
        sample.first + i * 5000,
        sample[1] + i,
        ...sample.skip(2),
      ]);
    }
    ride.update();
    expect(ride.recentTrail, ride.path.sublist(ride.path.length - 256));
    expect(requests, isEmpty);
  });

  test('local history survives login rotation and is isolated by profile and server', () async {
    Future<OfflineLibrary> login(String device, String host) async {
      final lib = OfflineLibrary(
        directory: () async => Directory('${root.path}/$device'),
        live: () async => false,
        api: (path, [body]) async => throw StateError('Unexpected API'),
        session: (host: host, deviceId: device, email: 'user@example.invalid'),
      );
      await lib.restore();
      addTearDown(lib.dispose);
      return lib;
    }

    const host = 'https://club.invalid';
    final a = await login('first', host);
    expect(await a.bindProfile(7), isTrue);
    expect(await a.bindProfile(9), isFalse);
    final folder = personalRoot(a.root, a.session!, 7);
    final ride = await SoloRide.begin(
      folder,
      7,
      null,
      const SoloPlan.free(),
      'Private',
    );
    final same = await login('first', host);
    expect(same.personal?.id, ride.id);
    final next = await login('second', host);
    expect(next.personal, isNull);
    await next.bindProfile(7);
    expect(next.personal?.id, ride.id);
    final other = await login('other', host);
    await other.bindProfile(9);
    expect(other.soloRides, isEmpty);
    final server = await login('server', 'https://other.invalid');
    await server.bindProfile(7);
    expect(server.soloRides, isEmpty);
  });

  test(
    'pause, interruption, recovery and local save never queue a club ride',
    () async {
      final ride = await record();
      expect(ride.count, 3);
      expect(ride.seconds, 10);
      expect(ride.ascent, 10);
      expect(ride.bike, 37);
      await expectLater(ride.journal!.finish(), throwsStateError);
      await expectLater(
        ride.journal!.upload((_) async => {}),
        throwsStateError,
      );
      await ride.photo([1, 2, 3]);
      await ride.journal!.file.writeAsString('[12', mode: FileMode.append);
      library.dispose();
      await restore();
      final restored = library.personal!;
      expect(restored.path, ride.path);
      expect(restored.ascent, 10);
      expect(restored.meters, ride.meters);
      expect(library.active, isNull);
      await library.resumePersonal(restored);
      fix(40);
      fix(45);
      await library.pausePersonal(restored);
      expect(restored.seconds, 15);
      expect(restored.breaks, [3]);
      expect(restored.meters, inInclusiveRange(115, 170));
      await library.savePersonal(restored, title: 'Tour du lac');
      expect(library.personal, isNull);
      library.dispose();
      await restore();
      await library.sync(manual: true);
      expect(requests, isEmpty);
      expect(library.recordings, isEmpty);
      final saved = library.soloRides.single;
      expect(saved.saved, isTrue);
      expect(saved.record['id'], -ride.id);
      expect(saved.owner, 7);
      expect(saved.name, 'Tour du lac');
      expect(
        sections(await saved.trace(), saved.breaks).map((part) => part.length),
        [3, 2],
      );
      expect((await saved.trace()).length, 5);
      expect((await saved.outline())['lines'], hasLength(2));
      expect(await saved.photos.single.readAsBytes(), [1, 2, 3]);
      await saved.assign(53);
      expect((await SoloRide.read(saved.dir)).bike, 53);
      await library.removePersonal(saved);
      expect(await saved.dir.exists(), isFalse);
      expect(library.soloRides, isEmpty);
    },
  );

  test(
    'exclusive GPS, lost signal and a short trace leave a recoverable ride',
    () async {
      live = true;
      await library.startPersonal(7, const SoloPlan.free(), 'Blocked');
      expect(library.soloRides, isEmpty);
      live = false;
      await library.startPersonal(7, const SoloPlan.free(), 'First');
      final r = library.personal!;
      await library.startPersonal(7, const SoloPlan.free(), 'Duplicate');
      expect(library.soloRides, hasLength(1));
      positions.addError(StateError('GPS unavailable'));
      await Future<void>.delayed(Duration.zero);
      expect(library.active, isNull);
      expect(library.message, contains('interrompu'));
      await expectLater(library.savePersonal(r), throwsFormatException);
      expect(r.saved, isFalse);
      await library.resumePersonal(r);
      fix(0);
      fix(5);
      await library.savePersonal(r);
      expect(r.saved, isTrue);
      expect(requests, isEmpty);
    },
  );

  test(
    'a long break creates separate steps without recording the gap',
    () async {
      final r = await record();
      await library.resumePersonal(r);
      fix(65);
      fix(70);
      await library.savePersonal(r);
      final traces = <List>[];
      final linked = <int>[];
      final club = SoloClub(r, (path, [body]) async {
        if (path == '/events') return {'id': 4};
        if (path == '/journeys') return {'id': 5 + traces.length};
        if (path.endsWith('/file')) {
          final upload = (body as FormData).files.single.value;
          final json = jsonDecode(await utf8.decodeStream(upload.finalize()));
          traces.add(json['geometry']['coordinates']);
          return {'file': 'route'};
        }
        expect(path, '/events/4/journey-steps');
        if (body != null) linked.add((body as Map)['journey_id']);
        return {
          'journey_steps': [
            for (final id in linked) {'journey_id': id},
          ],
        };
      });
      final form = EventFormData(
        name: 'Les lacs',
        description: null,
        startDate: DateTime(2027, 5, 1),
        endDate: null,
      );
      final path = await r.trace();
      final copy = ClubCopy(path, r.breaks, startRadius: 0, endRadius: 0);
      expect(await club.create(form, copy: copy), 4);
      expect(linked, [5, 6]);
      expect(traces, [path.sublist(0, 3), path.sublist(3)]);
    },
  );

  test(
    'explicit club copy strips private data and retries only missing work',
    () async {
      final r = await record();
      final calls = <String>[];
      bool fail = true;
      Future<Map<String, dynamic>> send(String path, [Object? payload]) async {
        calls.add(path);
        switch (path) {
          case '/events':
            return {'id': 12};
          case '/events/12':
            return {'status': 'Pending'};
          case '/journeys':
            return {'id': 13};
          case '/journeys/13/file':
            final file = (payload as FormData).files.single.value;
            final geo = jsonDecode(await utf8.decodeStream(file.finalize()));
            expect(geo, {
              'type': 'Feature',
              'properties': {},
              'geometry': {
                'type': 'LineString',
                'coordinates': await r.trace(),
              },
            });
            return {'file': 'route'};
          case '/events/12/journey-steps':
            if (payload == null) return {'journey_steps': []};
            expect(payload, {'journey_id': 13, 'name': 'Sortie du club'});
            if (fail) throw const SocketException('Interrupted');
            return {};
        }
        throw StateError(path);
      }

      final club = SoloClub(r, send);
      await expectLater(club.create(null), throwsStateError);
      await library.savePersonal(r);
      await expectLater(club.create(null), throwsStateError);
      expect(calls, isEmpty);
      final form = EventFormData(
        name: 'Sortie du club',
        description: null,
        startDate: DateTime(2027, 5, 1),
        endDate: null,
      );
      final copy = ClubCopy(
        await r.trace(),
        r.breaks,
        startRadius: 0,
        endRadius: 0,
      );
      await expectLater(
        club.create(form, copy: copy),
        throwsA(isA<SocketException>()),
      );
      fail = false;
      expect(await SoloClub(await SoloRide.read(r.dir), send).create(null), 12);
      expect(await club.create(null), 12);
      expect(calls, [
        '/events',
        '/journeys',
        '/journeys/13/file',
        '/events/12/journey-steps',
        '/events/12/journey-steps',
        '/events/12',
        '/events/12/journey-steps',
        '/events/12/journey-steps',
      ]);
    },
  );

  test(
    'the loop falls back to another sector and uses real leg results',
    () async {
      final legs = <Map<String, dynamic>>[];
      final planner = SoloPlanner(
        (leg) async {
          legs.add(leg);
          if (legs.length == 1) {
            return {'error': 'No route', 'unroutable': true};
          }
          return {
            'shape': [leg['start'], leg['end']],
            'seconds': 1700,
            'meters': 25000,
          };
        },
        (centers) async => {
          'stations': [
            for (final p in centers) {'point': p, 'ville': 'Aix-les-Bains'},
          ],
        },
      );
      final plan = await planner.loop([5.9, 45.55], 80, 0);
      expect(legs, hasLength(4));
      expect(plan.meters, 75000);
      expect(plan.targetKm, 80);
      expect(plan.via, 'Aix-les-Bains');
      expect(SoloPlan.read(plan.toJson()).via, plan.via);
      final previous = plan.toJson()
        ..remove('profile')
        ..remove('avoidTolls')
        ..remove('avoidHighways');
      expect(SoloPlan.read(previous).options.avoidTolls, isTrue);
      expect(plan.seconds, 5100);
      expect(plan.path.last, plan.path.first);
      expect(legs.last['avoidTolls'], isTrue);
      final dest = await planner.destination([5.9, 45.55], [5.81, 45.7], 'Lac');
      expect(legs.last['profile'], 'fast');
      expect(legs.last['avoidTolls'], isFalse);
      final scenic = await planner.destination(
        [5.9, 45.55],
        [5.81, 45.7],
        'Lac',
        options: const SoloRouteOptions(winding: true, avoidTolls: true),
      );
      expect(legs.last['profile'], 'winding');
      expect(legs.last['avoidHighways'], isFalse);
      expect(legs.last['avoidTolls'], isTrue);
      final restored = SoloPlan.read(scenic.toJson());
      expect(restored.options.winding, isTrue);
      expect(
        jsonDecode(restored.route)['properties']['avoidHighways'],
        isFalse,
      );
      expect(jsonDecode(restored.route)['properties']['avoidTolls'], isTrue);
      expect(dest.title, 'Lac');
      expect(SoloPlan.read(dest.toJson()).path, dest.path);
      await expectLater(
        planner.destination([5.9, 45.55], [5.9, 45.55], 'Lac'),
        throwsFormatException,
      );
      final broken = SoloPlanner(
        (leg) async => {
          'shape': [
            [1, 2],
            [5.81, 45.7],
          ],
          'meters': 10,
          'seconds': 5,
        },
        (p) async => null,
      );
      await expectLater(
        broken.destination([5.9, 45.55], [5.81, 45.7], 'Lac'),
        throwsFormatException,
      );
      await expectLater(
        broken.loop([5.9, 45.55], 80, 0),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'the loop shortcut compares three plans and restores without GPS, routing or tiles',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1400);
      addTearDown(tester.view.reset);
      final oldGps = gps.GeolocatorPlatform.instance;
      final start = _Start();
      gps.GeolocatorPlatform.instance = start;
      addTearDown(() => gps.GeolocatorPlatform.instance = oldGps);
      final oldTiles = PreviewTiles.shared;
      var tiles = 0, searches = 0, legs = 0;
      PreviewTiles.shared = PreviewTiles(
        fetch: (_, _) async {
          tiles++;
          throw const SocketException('No tiles');
        },
      );
      addTearDown(() => PreviewTiles.shared = oldTiles);
      final account = _Account();
      final client = DioClient(authPersistence: account);
      addTearDown(client.dio.close);
      client.addInterceptor(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            final total = [75000, 80500, 80000, 82000][legs ~/ 3];
            final meters = total ~/ 3 + (legs % 3 == 0 ? total % 3 : 0);
            legs++;
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: <String, dynamic>{
                  'shape': [request.data['start'], request.data['end']],
                  'meters': meters,
                  'seconds': 1800,
                },
              ),
            );
          },
        ),
      );
      final planner = OfflineLibrary(
        session: account.session.key,
        live: () async => false,
        directory: () async => root,
        api: (url, [body]) async {
          expect(url, '/fuel/stations');
          final name = [
            'Chambéry',
            'Aix-les-Bains',
            'Annecy',
            'Culoz',
          ][searches++];
          return {
            'stations': [
              for (final p in (body as Map)['centers'])
                {'point': p, 'ville': name},
            ],
          };
        },
      );
      addTearDown(planner.dispose);
      await tester.pumpWidget(
        RepositoryProvider.value(
          value: client,
          child: MaterialApp(
            theme: HollyTheme.light,
            home: SoloPage(
              library: planner,
              owner: 7,
              initialMode: SoloMode.loop,
            ),
          ),
        ),
      );
      Future<void> choose(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      expect(find.text('Environ 80 km'), findsOneWidget);
      expect(find.text('Démarrer avec guidage'), findsNothing);
      expect(find.text('Enregistrer uniquement'), findsNothing);
      expect(start.fixes, 0);
      await choose('Proposer une boucle');
      final first = tester.widget<SoloTrace>(find.byType(SoloTrace));
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(find.text('Destination'), findsNothing);
      expect(find.text('Autre boucle'), findsNothing);
      expect(find.text('75 km · 1 h 30 min'), findsOneWidget);
      expect(find.textContaining('Position non partagée'), findsOneWidget);
      expect(find.text('Démarrer avec guidage').hitTestable(), findsOneWidget);
      expect(find.text('Enregistrer uniquement').hitTestable(), findsOneWidget);
      tester.view.physicalSize = const Size(390, 1400);
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpAndSettle();
      await choose('Modifier');
      await choose('Garder cette boucle');
      expect(
        tester.widget<SoloTrace>(find.byType(SoloTrace)).path,
        same(first.path),
      );
      await choose('Modifier');
      await choose('Autre boucle');
      await choose('Modifier');
      await choose('Autre boucle');
      await choose('Modifier');
      expect(find.textContaining('75 km · 1 h 30 min'), findsOneWidget);
      expect(find.textContaining('−5 km · Objectif 80 km'), findsOneWidget);
      expect(find.textContaining('+500 m · Objectif 80 km'), findsOneWidget);
      expect(find.textContaining('Objectif atteint'), findsOneWidget);
      final before = tiles;
      await choose('Via Chambéry');
      final restored = tester.widget<SoloTrace>(find.byType(SoloTrace));
      expect(restored.path, same(first.path));
      expect((start.fixes, searches, legs, tiles), (3, 3, 9, before));
      expect(find.text('75 km · 1 h 30 min'), findsOneWidget);
      await choose('Modifier');
      await choose('Autre boucle');
      await choose('Modifier');
      expect(find.text('Via Chambéry'), findsNothing);
      expect(find.text('Via Culoz'), findsOneWidget);
      expect(planner.personal, isNull);
    },
  );

  Future<void> waitFor(WidgetTester tester, bool Function() done) async {
    // The GPS journal deliberately uses durable file writes. Give real I/O
    // a turn between frames while Flutter's animation clock remains fake.
    for (int i = 0; i < 120 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue);
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets(
    'Private history opens the full local report and replays the selected section only',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 870);
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        final ride = await record();
        await library.resumePersonal(ride);
        fix(65);
        fix(70);
        await library.savePersonal(ride);
        library.dispose();
        await restore();
      });
      final saved = library.soloRides.single;
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: SoloDetail(library: library, ride: saved),
        ),
      );
      await waitFor(
        tester,
        () => find.text('Bilan moto').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Bilan moto'));
      await tester.pumpAndSettle();
      final report = tester.widget<RideReport>(find.byType(RideReport));
      expect(report.journey.totalTime, 15);
      expect(report.ride.mine, isTrue);
      expect(find.text('Comparer'), findsNothing);
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SoloTrace));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tronçon 2 sur 2'));
      await waitFor(tester, () => find.byType(RideMap).evaluate().isNotEmpty);
      final map = tester.widget<RideMap>(find.byType(RideMap));
      expect(map.fileUrl, isNull);
      expect(map.eventId, isNull);
      final replay = jsonDecode(prepareReplay(map.localGeoJson!));
      expect(replay['points'], hasLength(2));
      expect(
        (replay['metrics'] as List).map((metric) => metric['label']),
        containsAll(['Altitude', 'Vitesse', 'Pente']),
      );
      await tester.tap(find.byTooltip('Bilan moto'));
      // The replay map behind the sheet can keep animating indefinitely.
      await waitFor(
        tester,
        () => find.byType(RideReport).evaluate().isNotEmpty,
      );
      expect(
        tester.widget<RideReport>(find.byType(RideReport)).ride,
        same(report.ride),
      );
      expect(requests, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets('A missing private journal keeps its summary until removal', (
    tester,
  ) async {
    final saved = await tester.runAsync(() async {
      final ride = await record();
      await library.savePersonal(ride);
      await File('${ride.dir.path}/track.open').delete();
      return ride;
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: SoloDetail(library: library, ride: saved!),
      ),
    );
    await waitFor(
      tester,
      () => find.textContaining('Tracé GPS indisponible').evaluate().isNotEmpty,
    );
    expect(find.text('Dénivelé +'), findsOneWidget);
    expect(find.text('Bilan moto'), findsNothing);
    await tester.runAsync(() => library.removePersonal(saved));
    await tester.pumpAndSettle();
    expect(find.text('Cette balade n’est plus disponible.'), findsOneWidget);
    expect(find.byType(SoloTrace), findsNothing);
    expect(find.byTooltip('Supprimer la balade'), findsNothing);
    expect(requests, isEmpty);
  });

  testWidgets(
    'one tap starts the private log and opens Ride until the rider returns',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: SoloPage(library: library, owner: 7),
        ),
      );
      final primary = find.text('Rouler en mode Ride');
      await tester.ensureVisible(primary);
      await tester.pumpAndSettle();
      await tester.tap(primary);
      await waitFor(tester, () => find.byType(RideMode).evaluate().isNotEmpty);
      final ride = library.personal!;
      expect(library.active, same(ride.journal));
      expect(library.soloRides, hasLength(1));
      expect(ride.mode, SoloMode.free);
      expect(requests, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(SoloDetail), findsOneWidget);
      expect(find.byType(RideMode), findsNothing);
      expect(library.active, same(ride.journal));
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => library.pausePersonal(ride));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'Ride can start without GPS or a route and leaves the recorder running',
    (tester) async {
      await tester.runAsync(
        () => library.startPersonal(7, const SoloPlan.free(), 'Balade'),
      );
      final journal = library.active;
      final ride = library.personal!;
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: SoloDetail(library: library, ride: ride),
        ),
      );
      final free = find.text('GPS en mode Ride');
      await tester.scrollUntilVisible(free, 200);
      await tester.pumpAndSettle();
      await tester.tap(free);
      await tester.pumpAndSettle();
      final dashboard = tester.widget<RideMode>(find.byType(RideMode));
      expect(dashboard.stage.free, isTrue);
      expect(dashboard.people, isNull);
      expect(dashboard.privateGps?.isBroadcast, isTrue);
      expect(find.text('Recherche du signal GPS'), findsOneWidget);
      expect(find.text('Carte indisponible'), findsOneWidget);
      final router = find.widgetWithText(
        FilledButton,
        'Choisir une destination',
      );
      expect(tester.widget<FilledButton>(router).onPressed, isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(library.active, same(journal));
      expect(requests, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => library.pausePersonal(ride));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'a stale speed cannot unlock destructive actions; a parked rider can pause',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 910);
      addTearDown(t.view.reset);
      await t.runAsync(() async {
        start = DateTime.now().subtract(const Duration(seconds: 27));
        await library.startPersonal(7, const SoloPlan.free(), 'Balade');
        fix(0);
        fix(5);
        fix(10);
      });
      final ride = library.personal!;
      await waitFor(t, () => ride.count == 3);
      final last = ride.lastFix!;
      expect(ride.stoppedAt(last + 3000), isFalse);
      ride.journal!.fixes.last[5] = 0;
      expect(
        ride.stoppedAt(last + 3000),
        isFalse,
        reason: 'Coordinates still show movement even at reported speed zero.',
      );
      ride.journal!.fixes.last[5] = 1300;
      expect(ride.hasReliableFix(last + 17000), isFalse);
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: SoloDetail(library: library, ride: ride),
        ),
      );
      expect(find.text('47 km/h'), findsNothing);
      expect(find.text('Recherche du signal GPS'), findsOneWidget);
      expect(find.text('Terminer la balade'), findsNothing);
      expect(
        t
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.delete_outline),
            )
            .onPressed,
        isNull,
      );
      await t.tap(find.text('Je suis stationné · Mettre en pause'));
      await t.pumpAndSettle();
      expect(library.active, isNotNull);
      await t.tap(find.text('Je suis à l’arrêt'));
      await waitFor(t, () => library.active == null);
      await t.pumpAndSettle();
      expect(find.text('Terminer la balade'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('back from private history preserves the chosen loop distance', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 885);
    addTearDown(t.view.reset);
    final oldTiles = PreviewTiles.shared;
    PreviewTiles.shared = PreviewTiles(
      fetch: (_, _) async => throw const SocketException('No tiles'),
    );
    addTearDown(() => PreviewTiles.shared = oldTiles);
    await t.runAsync(() async {
      final r = await record();
      await library.savePersonal(r);
    });
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: SoloPage(library: library, owner: 7, initialMode: SoloMode.loop),
      ),
    );
    await t.pumpAndSettle();
    t.widget<Slider>(find.byType(Slider)).onChanged!(120);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Mes balades privées'));
    await t.pumpAndSettle();
    expect(find.text('Mes balades'), findsOneWidget);
    expect(find.text('Nouvelle balade'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Environ 120 km'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a full journal offers completion and no impossible restart', (
    t,
  ) async {
    final ride = (await t.runAsync(record))!;
    final fixes = ride.journal!.fixes;
    fixes.addAll(
      List.filled(Recording.maxPoints - fixes.length - 1, fixes.last),
    );
    expect(ride.nearlyFull, isTrue);
    fixes.add(fixes.last);
    expect(ride.full, isTrue);
    expect(ride.nearlyFull, isFalse);
    await library.resumePersonal(ride);
    expect(library.active, isNull);
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: SoloDetail(library: library, ride: ride),
      ),
    );
    expect(find.text('Journal plein'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Terminer la balade'), 200);
    expect(find.text('Reprendre le GPS'), findsNothing);
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Terminer la balade'),
          )
          .onPressed,
      isNotNull,
    );
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('start, record, pause, name, save and decline club transfer', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 870);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: RepaintBoundary(key: key, child: child),
        ),
        home: SoloPage(library: library, owner: 7),
      ),
    );
    Future<void> tap(String label) async {
      final item = find.text(label);
      await tester.ensureVisible(item);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(item);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
    }

    expect(find.text('Radar des précipitations'), findsOneWidget);
    await tap('Enregistrer uniquement');
    await waitFor(
      tester,
      () =>
          library.active != null &&
          find.text('Mettre en pause').evaluate().isNotEmpty,
    );
    expect(find.text('Guidage GPS'), findsNothing);
    expect(find.text('GPS en mode Ride'), findsOneWidget);
    start = DateTime.now().subtract(const Duration(seconds: 40));
    for (final i in [0, 5, 10, 15, 20, 25, 30, 35]) {
      fix(i);
    }
    await waitFor(tester, () => library.personal?.count == 8);
    fix(40, speed: 0, location: 35);
    await waitFor(tester, () => library.personal?.count == 9);
    await tap('Mettre en pause');
    await waitFor(tester, () => library.active == null && !library.starting);
    expect(find.text('GPS en mode Ride'), findsNothing);
    await tap('Terminer la balade');
    await tester.enterText(find.byType(TextFormField), 'Crêtes de Chartreuse');
    await tap('Enregistrer');
    await waitFor(
      tester,
      () =>
          library.soloRides.single.saved &&
          find.text('Créer une sortie du club').evaluate().isNotEmpty &&
          find.byType(LinearProgressIndicator).evaluate().isEmpty,
    );
    expect(library.soloRides.single.name, 'Crêtes de Chartreuse');
    expect(find.text('GPS en mode Ride'), findsNothing);
    await capture(tester, key, 'saved-night');
    await tap('Créer une sortie du club');
    await waitFor(tester, () => find.text('Continuer').evaluate().isNotEmpty);
    await tap('Annuler');
    expect(requests, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  for (final mode in [SoloMode.loop, SoloMode.destination]) {
    testWidgets('personal ride buttons have separate tap targets · $mode', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1050);
      addTearDown(tester.view.reset);
      final plan = SoloPlan(
        mode,
        'Lac',
        [
          [5.93, 45.55],
          [5.94, 45.56],
          if (mode == SoloMode.loop) [5.93, 45.55],
        ],
        2500,
        360,
      );
      await tester.runAsync(() => library.startPersonal(7, plan, 'Lac'));
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: SoloDetail(library: library, ride: library.personal!),
        ),
      );
      final buttons = [
        find.widgetWithText(FilledButton, 'Guidage GPS'),
        find.widgetWithText(OutlinedButton, 'Suivre en mode Ride'),
        if (mode == SoloMode.destination)
          find.widgetWithText(TextButton, 'Ouvrir Google Maps'),
        find.widgetWithText(OutlinedButton, 'Mettre en pause'),
        find.widgetWithText(FilledButton, 'Terminer la balade'),
      ];
      for (var i = 1; i < buttons.length; i++) {
        final gap =
            tester.getTopLeft(buttons[i]).dy -
            tester.getBottomLeft(buttons[i - 1]).dy;
        expect(gap, greaterThanOrEqualTo(12));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => library.pausePersonal(library.personal!));
    });
  }

  for (final (name, width, scale) in [
    ('day', 390.0, 1.0),
    ('night', 360.0, 1.0),
    ('large', 320.0, 1.5),
  ]) {
    testWidgets('personal ride controls and private stats · $name', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      final size = Size(width, 850);
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      Future<void> render(Widget page) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: name == 'day' ? HollyTheme.light : HollyTheme.dark,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: RepaintBoundary(key: key, child: page),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await render(SoloPage(library: library, owner: 7));
      expect(find.text('Rouler en mode Ride'), findsOneWidget);
      expect(find.text('Enregistrer uniquement'), findsOneWidget);
      await capture(tester, key, 'solo-$name');
      await tester.tap(find.text('Boucle'));
      await tester.pumpAndSettle();
      expect(find.text('Environ 80 km'), findsOneWidget);
      await capture(tester, key, 'loop-$name');
      await tester.tap(find.text('Destination'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(library.personal, isNull);
      final r = await tester.runAsync(record);
      await render(SoloDetail(library: library, ride: r!));
      expect(find.text('En pause'), findsOneWidget);
      expect(find.text('Reprendre le GPS'), findsOneWidget);
      await capture(tester, key, 'stats-$name');
      await tester.ensureVisible(find.text('Terminer la balade'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terminer la balade'));
      await tester.pumpAndSettle();
      expect(find.text('Nom de la balade'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(r.saved, isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
