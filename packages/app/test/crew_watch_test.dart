import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/event/group/crew_panel.dart';
import 'package:hollybike/event/group/crew_route.dart';
import 'package:hollybike/event/group/crew_tracker.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_receive_position.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'ride_mode_test.dart' show liveDetails;

const start = 1800000000000;
int time(int sec) => start + sec * 1000;

RideGroup group(
  int sec, {
  int self = 1,
  bool pause = false,
  bool live = true,
  bool left = false,
  Map<int, (String, int)> signals = const {},
}) {
  Map<String, dynamic> member(
    int id,
    String name, {
    String duty = 'rider',
    String pace = 'main',
    int? pilot,
  }) => {
    'name': name,
    'id': id,
    'pace': pace,
    'duty': duty,
    'pilot': pilot,
    'organizer': id == 3,
    'attendance': 'here',
    if (pause && id == 3) ...{'signal': 'pause', 'reported': time(10)},
    if (signals[id] case final status?) ...{
      'signal': status.$1,
      'reported': time(status.$2),
    },
  };
  return RideGroup.fromJson({
    'self': self,
    'now': time(sec),
    'phase': live ? 'Now' : 'Finished',
    'start': start,
    'members': [
      member(1, 'Inès', duty: 'lead'),
      member(2, 'Rémy', duty: 'sweep'),
      if (!left) member(3, 'Camille Dupont'),
      member(4, 'Zoé', pilot: 3),
      member(5, 'Paul', pace: 'easy'),
      member(6, 'Alexandre de Saint-Martin'),
      member(7, 'Anaïs'),
    ],
  });
}

WebsocketReceivePosition fix(
  int id,
  int t, {
  double north = 50,
  double east = 0,
  double speed = 12,
}) => WebsocketReceivePosition(
  type: 'receive-user-position',
  userId: id,
  latitude: 45 + north / 111195,
  longitude: 6 + east / 78627,
  speed: speed,
  altitude: 300,
  time: DateTime.fromMillisecondsSinceEpoch(time(t)),
);

String get raw => jsonEncode({
  'type': 'Feature',
  'geometry': {
    'type': 'LineString',
    'coordinates': [
      [6, 45],
      [6, 45.02],
      [6, 45.04],
    ],
  },
  'properties': {
    'roadbook': {
      'version': 1,
      'doc': {
        'avoidTolls': true,
        'stops': [
          for (final name in ['Départ', 'Belvédère du lac', 'Arrivée'])
            {'name': name, 'pause': 0, 'kind': 'pause'},
        ],
      },
      'sections': [
        {'end': 1, 'seconds': 240},
        {'end': 2, 'seconds': 220},
      ],
    },
  },
});
CrewStage get stage => CrewStage.read(raw, [0, 15, 0], 'Chambéry');
List<Concern> concerns(
  CrewTracker c,
  int t, {
  int self = 1,
  bool pause = false,
}) => c
    .report(group(t, self: self, pause: pause), time(t))
    .notices
    .map((n) => n.concern)
    .toList();

Position myFix({double speed = 0, int age = 0}) => Position(
  longitude: 6,
  latitude: 45,
  accuracy: 4,
  speed: speed,
  speedAccuracy: .2,
  heading: 0,
  headingAccuracy: 1,
  altitude: 100,
  altitudeAccuracy: 1,
  timestamp: DateTime.now().subtract(Duration(seconds: age)),
);

CrewWatch watch() {
  final client = DioClient(host: 'http://127.0.0.1/api');
  final w = CrewWatch(RideGroupApi(client, 42), 1, () => null);
  addTearDown(() {
    w.dispose();
    client.dio.close();
  });
  return w;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  test('navigation only exposes fresh, shared pilots of the current pace', () {
    final w = watch()
      ..connection(true)
      ..update(group(10));
    for (final id in [1, 3, 4, 5, 9]) {
      w.receive(fix(id, 10));
    }
    final p = w.positions.single;
    expect(p.member.id, 3);
    expect(p.time, time(10));
    expect(p.point.x, fix(3, 10).longitude);
    expect(w.positions.clear, throwsUnsupportedError);
    w.update(group(31));
    expect(w.positions, isEmpty);
    w.receive(fix(3, 31));
    expect(w.positions.single.member.id, 3);
    w.withdraw(3);
    expect(w.positions, isEmpty);
    w.receive(fix(3, 32));
    w.update(group(33, left: true));
    w.update(group(34));
    expect(w.positions, isEmpty);
    w.receive(fix(3, 34));
    w.connection(false);
    w.connection(true);
    expect(w.positions, isEmpty);
    w.receive(fix(3, 35));
    w.update(group(35, live: false));
    expect(w.positions, isEmpty);
    expect(w.report, isNull);
  });
  test(
    'navigation status priority, freshness and lifecycle follow the roster',
    () {
      const signals = {
        1: ('fuel', 50),
        2: ('mechanical', 25),
        3: ('pause', 45),
        4: ('meet', 30),
        5: ('fuel', 40),
        6: ('unknown', 40),
        7: ('ok', 70),
      };
      final w = watch()..update(group(55, signals: signals));
      expect(w.signals.map((m) => m.id), [2, 3, 4]);
      expect(w.signals.clear, throwsUnsupportedError);
      w.update(group(56, left: true, signals: signals));
      expect(w.signals.map((m) => m.id), [2, 4]);
      w.update(group(57));
      expect(w.signals, isEmpty);
      w.update(group(980, signals: signals));
      expect(w.signals, isEmpty);
      w.connection(true);
      w.update(group(981, signals: const {3: ('fuel', 980)}));
      w.receive(fix(3, 981));
      expect(w.signals.single.id, 3);
      expect(w.positions.single.member.id, 3);
      w.didChangeAppLifecycleState(AppLifecycleState.paused);
      w.update(group(982, signals: const {3: ('fuel', 980)}));
      w.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(w.signals, isEmpty);
      expect(w.positions, isEmpty);
      expect(w.report, isNull);
    },
  );
  test('stationary evidence expires, a declared pause is distinct and never inferred from silence', () {
    final c = CrewTracker();
    for (var t = 0; t <= 120; t += 5) {
      c.accept(fix(3, t, speed: 0), time(t));
      if (t < 120) expect(concerns(c, t), isEmpty);
    }
    expect(concerns(c, 120), [Concern.stopped]);
    expect(concerns(c, 120, pause: true), [Concern.pause]);
    expect(concerns(c, 141), isEmpty);
    expect(concerns(c, 180), isEmpty);
    expect(concerns(c, 181, pause: true), [Concern.stale]);
    expect(concerns(c, 181, self: 2), [Concern.stale]);
    expect(concerns(c, 181, self: 6), isEmpty);
    c.accept(fix(3, 185, speed: 0), time(185));
    expect(concerns(c, 185), isEmpty);
    expect(concerns(c, 486), isEmpty);
  });
  test('a gap in samples, unknown speed or drift cannot prove a stop', () {
    for (final mode in [0, 1, 2]) {
      final c = CrewTracker();
      for (var t = 0; t <= 135; t += 5) {
        if (mode == 0 && t >= 45 && t <= 75) continue;
        c.accept(
          fix(
            3,
            t,
            north: mode == 1 ? t.toDouble() : 50,
            speed: mode == 2 ? -1 : 0,
          ),
          time(t),
        );
      }
      expect(concerns(c, 135), isEmpty);
    }
  });
  test(
    'route departure is persistent, subgroup scoped and withdrawn immediately',
    () {
      final c = CrewTracker()..stage = stage;
      for (var t = 0; t <= 15; t += 5) {
        for (final id in [3, 4, 5]) {
          c.accept(fix(id, t, east: 190), time(t));
        }
        if (t < 15) expect(concerns(c, t), isEmpty);
      }
      expect(concerns(c, 15), [Concern.offRoute]);
      expect(concerns(c, 15, self: 2), [Concern.offRoute]);
      expect(concerns(c, 15, self: 3), isEmpty);
      c.accept(fix(3, 12), time(16));
      c.accept(fix(3, 80), time(16));
      c.accept(fix(3, 16, north: 8000), time(16));
      expect(concerns(c, 16), [Concern.offRoute]);
      c.accept(fix(3, 20, east: 90), time(20));
      expect(concerns(c, 20), [Concern.offRoute]);
      c.accept(fix(3, 25, east: 40), time(25));
      expect(concerns(c, 25), isEmpty);
      c.forget(3);
      expect(concerns(c, 100), isEmpty);
    },
  );
  test('only an isolated pilot triggers separation, even without a route', () {
    final c = CrewTracker();
    for (var t = 0; t <= 20; t += 5) {
      for (final id in [1, 2, 3]) {
        c.accept(fix(id, t, north: id == 3 ? 1900 : 50), time(t));
      }
      final report = c.report(group(t), time(t));
      expect(report.notices.map((n) => n.member.id), t < 20 ? [] : [3]);
    }
    expect(concerns(c, 20), [Concern.separated]);
    c.accept(fix(6, 25, north: 1820), time(25));
    expect(concerns(c, 25), isEmpty);
    expect(c.report(group(25, live: false), time(25)).meeting, isNull);
    expect(concerns(c, 100), isEmpty);
  });
  test('the board and Ride clear notices on withdrawal, removal, lost socket or revoked session', () {
    final w = watch()..connection(true);
    void stop() {
      for (var t = 0; t <= 120; t += 5) {
        w.update(group(t));
        w.receive(fix(3, t, speed: 0));
        w.tick();
      }
      expect(w.report!.notices.single.concern, Concern.stopped);
    }

    stop();
    w.withdraw(3);
    expect(w.report!.notices, isEmpty);
    w.invalidate();
    stop();
    w.update(group(125, left: true));
    expect(w.report!.notices, isEmpty);
    w.invalidate();
    stop();
    w.connection(false);
    expect(w.report!.notices, isEmpty);
    w.update(group(130, self: 2));
    expect(w.report, isNull);
  });
  test('a stage change discards delayed downloads, suggestions and obsolete deviations', () async {
    final client = DioClient(host: 'http://127.0.0.1/api');
    final lateResponse = Completer<http.Response>();
    final paths = <String>[];
    final event = liveDetails();
    var step = 2;
    final w = CrewWatch(
      RideGroupApi(client, 42),
      7,
      () => RideStage.current(event.copyWith(currentStepId: step)),
      client: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/2') return lateResponse.future;
        return http.Response(
          raw,
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(() {
      w.dispose();
      client.dio.close();
    });
    w.connection(true);
    w.update(group(0, self: 7));
    await Future<void>.delayed(Duration.zero);
    expect(w.loading, isTrue);
    final loaded = Completer<void>();
    w.addListener(() {
      if (w.report?.meeting != null && !loaded.isCompleted) loaded.complete();
    });
    step = 3;
    w.tick();
    await loaded.future.timeout(const Duration(seconds: 8));
    final meeting = w.report!.meeting!;
    expect(w.stillCurrent(meeting), isTrue);
    lateResponse.complete(http.Response('bad', 500));
    await Future<void>.delayed(Duration.zero);
    expect(w.stillCurrent(meeting), isTrue);
    expect(paths, ['/2', '/3']);
    step = 999;
    expect(w.stillCurrent(meeting), isFalse);
    w.tick();
    expect(w.report!.meeting, isNull);
    expect(paths, ['/2', '/3']);
  });

  test('the furthest fresh pilot determines a shared fixed stop, respecting stage overrides', () {
    final c = CrewTracker()..stage = stage;
    c.accept(fix(1, 0, north: 150), time(0));
    c.accept(fix(5, 0, north: 3000), time(0));
    Meeting point(int t) => c.report(group(t), time(t)).meeting!;
    expect(point(0).name, 'Belvédère du lac');
    expect(point(0).point.y, closeTo(45.02, .00001));
    c.accept(fix(3, 5, north: 2225), time(5));
    expect(point(5).finish, isFalse);
    c.accept(fix(3, 10, north: 2400), time(10));
    expect(point(10).finish, isTrue);
    c.forget(3);
    expect(point(10).finish, isFalse);
    expect(point(30).name, 'Chambéry');
    expect(CrewStage.read(raw, null, 'Arrivée').next(50).finish, isTrue);
  });
  test('a requested leg sends only local start and the planned stop, with road exclusions', () async {
    final meeting = stage.next(50);
    final calls = <Map>[];
    Future<Map<String, dynamic>> route(Map<String, dynamic> data) async {
      calls.add(data);
      return {
        'shape': [
          data['start'],
          [6, 45.01],
          data['end'],
        ],
        'junctions': [
          {'index': 1, 'road': 'D 42'},
        ],
      };
    }

    for (final bad in [myFix(speed: 2), myFix(speed: -1), myFix(age: 8)]) {
      await expectLater(crewLeg(bad, meeting, route), throwsFormatException);
    }
    expect(calls, isEmpty);
    final data = await crewLeg(myFix(), meeting, route);
    expect(calls.single, {
      'start': [6.0, 45.0],
      'end': [6.0, 45.02],
      'profile': 'fast',
      'avoidTolls': true,
      'avoidHighways': false,
    });
    final guide = GuideRoute.read(jsonDecode(prepareCrewLeg(data)));
    expect(guide.cues.first.road, 'D 42');
    expect(guide.avoidTolls, isTrue);
    await expectLater(
      crewLeg(
        myFix(),
        meeting,
        (_) async => {
          'shape': [
            [6, 45],
            [6, 45.03],
          ],
        },
      ),
      throwsFormatException,
    );
  });
  for (final size in [const Size(320, 590), const Size(700, 300)]) {
    testWidgets('a marshal alert preserves directions and controls at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final w = watch()
        ..connection(true)
        ..update(group(0));
      w.receive(fix(6, 0));
      w.update(group(65));
      final route = GuideRoute.read(
        jsonDecode(
          prepareCrewLeg({
            'type': 'Feature',
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                [6, 45],
                [6, 45.002],
                [6.02, 45.002],
              ],
            },
            'properties': {
              'junctions': [
                {'index': 1, 'road': 'D 42'},
              ],
            },
          }),
        ),
      );
      final session = GuideSession(route)
        ..accept(const GuideFix(Location(6, 45), 0, 3, 12, 0), 0);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: key,
            child: GuidePanel(
              title: 'Col du Granier',
              banner: CrewBanner(watch: w),
              session: session,
              day: false,
              voice: true,
              preparing: false,
              recalculate: true,
              now: 0,
              onVoice: () {},
              onSun: () {},
              onRecalculate: () {},
              retry: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Position ancienne'), findsOneWidget);
      final before = tester.getRect(find.text('Tournez à droite'));
      expect(before.overlaps(tester.getRect(find.byType(CrewBanner))), isFalse);
      await capture(tester, key, 'crew-ride-${size.width.toInt()}');
      w.withdraw(6);
      await tester.pumpAndSettle();
      expect(find.text('Position ancienne'), findsNothing);
      expect(tester.getRect(find.text('Tournez à droite')), before);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final theme in ['night', 'day', 'large']) {
    testWidgets('regrouping and marshal alerts · $theme', (tester) async {
      tester.view.physicalSize = Size(theme == 'large' ? 320 : 390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final w = watch()..connection(true);
      for (var t = 0; t <= 120; t += 5) {
        w.update(group(t));
        w.receive(fix(3, t, speed: 0));
        if (t <= 55) w.receive(fix(6, t));
        w.tick();
      }
      final key = GlobalKey();
      Meeting? selected;
      final report = w.report!;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme == 'day' ? HollyTheme.light : HollyTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(theme == 'large' ? 1.65 : 1),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: Column(
                children: [
                  CrewBanner(watch: w),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        CrewPanel(
                          report: (
                            notices: report.notices,
                            meeting: stage.next(50),
                            marshal: true,
                          ),
                          connected: true,
                          loading: false,
                          busy: false,
                          onJoin: (v) => selected = v,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Immobile · 2 min'), findsNWidgets(2));
      expect(find.textContaining('arrêt inconnu'), findsOneWidget);
      await capture(tester, key, 'crew-$theme');
      expect(selected, isNull);
      final join = find.text('Rejoindre le groupe');
      await tester.ensureVisible(join);
      await tester.tap(join);
      expect(selected!.name, 'Belvédère du lac');
      w.withdraw(3);
      await tester.pumpAndSettle();
      expect(find.text('Immobile · 2 min'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
