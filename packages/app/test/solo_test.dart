import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show FormData;
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' as gps;
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/journey/screens/ride_mode.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/recording.dart' show personalRoot;
import 'package:hollybike/solo/club_copy.dart';
import 'package:hollybike/solo/solo_club.dart';
import 'package:hollybike/solo/solo_detail.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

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
  void fix(int offset, {double accuracy = 4}) => positions.add(
    gps.Position(
      longitude: 5.93 + offset / 10000,
      latitude: 45.55 + (offset % 8) / 20000,
      timestamp: start.add(Duration(seconds: offset)),
      altitude: 315 + offset.toDouble(),
      accuracy: accuracy,
      altitudeAccuracy: 1,
      heading: 1,
      headingAccuracy: 1,
      speed: 13,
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
            for (final p in centers) {'point': p},
          ],
        },
      );
      final plan = await planner.loop([5.9, 45.55], 80, 0);
      expect(legs, hasLength(4));
      expect(plan.meters, 75000);
      expect(plan.seconds, 5100);
      expect(plan.path.last, plan.path.first);
      expect(legs.last['avoidTolls'], isTrue);
      final dest = await planner.destination([5.9, 45.55], [5.81, 45.7], 'Lac');
      expect(legs.last['profile'], 'fast');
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
    Future<void> waitFor(bool Function() done) async {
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

    Future<void> tap(String label) async {
      final item = find.text(label);
      await tester.ensureVisible(item);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(item);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
    }

    expect(find.text('Radar des précipitations'), findsOneWidget);
    await tap('Démarrer le GPS');
    await waitFor(
      () =>
          library.active != null &&
          find.text('Mettre en pause').evaluate().isNotEmpty,
    );
    expect(find.text('Guidage GPS'), findsNothing);
    expect(find.text('GPS en mode Ride'), findsOneWidget);
    for (final i in [0, 5, 10, 15, 20, 25, 30, 35]) {
      fix(i);
    }
    await waitFor(() => library.personal?.count == 8);
    await tap('Mettre en pause');
    await waitFor(() => library.active == null && !library.starting);
    expect(find.text('GPS en mode Ride'), findsNothing);
    await tap('Terminer la balade');
    await tester.enterText(find.byType(TextFormField), 'Crêtes de Chartreuse');
    await tap('Enregistrer');
    await waitFor(
      () =>
          library.soloRides.single.saved &&
          find.text('Créer une sortie du club').evaluate().isNotEmpty &&
          find.byType(LinearProgressIndicator).evaluate().isEmpty,
    );
    expect(library.soloRides.single.name, 'Crêtes de Chartreuse');
    expect(find.text('GPS en mode Ride'), findsNothing);
    await capture(tester, key, 'saved-night');
    await tap('Créer une sortie du club');
    await waitFor(() => find.text('Continuer').evaluate().isNotEmpty);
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
      expect(find.text('Démarrer le GPS'), findsOneWidget);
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
