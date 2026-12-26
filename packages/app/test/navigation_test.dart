import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' as gps;
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

Location p(num east, num north) => Location(
  5.92 + east / (111195 * math.cos(45.55 * math.pi / 180)),
  45.55 + north / 111195,
);
Map<String, dynamic> track({bool named = true}) => jsonDecode(
  prepareReplay(
    geometry(
      [
        for (final pos in [
          p(0, 0),
          p(0, 300),
          p(500, 300),
          p(500, 700),
          p(900, 700),
        ])
          pos.coordinates,
      ],
      properties: named
          ? {
              'roadbook': {
                'junctions': [
                  {'index': 1, 'road': 'D 912', 'roundabout': false},
                  {'index': 2, 'road': 'Route des Bauges', 'roundabout': true},
                  {'index': 3, 'road': 'D 9', 'roundabout': false},
                ],
                'doc': {'avoidHighways': true, 'avoidTolls': true},
              },
            }
          : {},
    ),
  ),
);

GuideSession journey() => GuideSession(GuideRoute.read(track()));
GuideFix fix(
  num east,
  num north,
  int time, {
  double heading = 0,
  double speed = 12,
  double accuracy = 5,
}) => GuideFix(p(east, north), time, accuracy, speed, heading);

ReturnRequest leave(GuideSession s) {
  s.accept(fix(0, 80, 0), 0);
  s.accept(fix(90, 90, 2000), 2000);
  expect(s.off, isTrue);
  expect(s.request(2000), isNull);
  s.accept(fix(120, 100, 4000), 4000);
  expect(s.request(4000), isNull);
  s.accept(fix(140, 110, 6000), 6000);
  expect(s.announcement(), contains('quitté'));
  expect(s.deviated, isTrue);
  return s.request(6000)!;
}

GuideRoute link(ReturnRequest req) => GuideRoute.read(
  jsonDecode(
    prepareReplay(
      geometry([
        req.start.coordinates,
        p(140, 260).coordinates,
        req.end.coordinates,
      ]),
    ),
  ),
  connector: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  test('road changes, announcements at speed and arrival are not repeated', () {
    final s = journey();
    expect(s.next.direction, Direction.right);
    expect(s.next.road, 'D 912');
    expect(s.accept(fix(0, 60, 0), 0), isTrue);
    expect(s.announcement(), isNull);
    s.accept(fix(0, 150, 5000), 5000);
    expect(s.announcement(), 'Dans 150 mètres, Tournez à droite, D 912');
    expect(s.announcement(), isNull);
    s.accept(fix(0, 260, 10000), 10000);
    expect(s.announcement(), contains('40 mètres'));
    expect(s.announcement(), isNull);
    s.accept(fix(22, 300, 14000, heading: 90), 14000);
    expect(s.next.direction, Direction.circle);
    expect(s.next.spoken, contains('Route des Bauges'));
    s.accept(fix(898, 700, 78000, heading: 90), 78000);
    expect(s.arrived, isTrue);
    expect(s.announcement(), 'Vous êtes arrivé');
    expect(s.announcement(), isNull);
  });

  test(
    'unnamed GPX has bend warnings, never invented road names or intersections',
    () {
      final route = GuideRoute.read(track(named: false));
      expect(route.cues.first.estimated, isTrue);
      expect(route.cues.first.spoken, 'Virage à droite');
      expect(route.cues[1].direction, Direction.left);
      expect(route.cues.first.road, isEmpty);
      expect(route.cues.last.direction, Direction.finish);
    },
  );

  test(
    'solo leg junctions survive composition, local restore and replay sampling',
    () async {
      final plan = await SoloPlanner(
        (leg) async => {
          'shape': [leg['start'], p(0, 300).coordinates, leg['end']],
          'meters': 800,
          'seconds': 50,
          'junctions': [
            {'index': 1, 'road': 'D 1', 'roundabout': false},
          ],
        },
        (_) async => null,
      ).destination(p(0, 0).coordinates, p(500, 300).coordinates, 'Lac');
      final route = GuideRoute.read(
        jsonDecode(prepareReplay(SoloPlan.read(plan.toJson()).route)),
      );
      expect(route.cues.first.road, 'D 1');
      expect(route.cues.first.at, closeTo(300, 1));
    },
  );

  test(
    'stale or implausible fixes never trigger a detour or advance the trip',
    () {
      final s = journey();
      s.accept(fix(0, 60, 0), 0);
      expect(s.accept(fix(0, 95, 500), 20000), isFalse);
      expect(s.accept(fix(0, 95, 1000, accuracy: 55), 1000), isFalse);
      expect(s.accept(fix(500, 300, 1000), 1000), isFalse);
      expect(s.accept(fix(0, 90, 0), 1000), isFalse);
      expect(s.fresh(13000), isFalse);
      expect(s.at, closeTo(60, .5));
      expect(s.request(13000), isNull);
    },
  );

  test('return link honors exclusions, restores the original and never mutates its shape', () {
    final s = journey();
    final request = leave(s);
    expect(request.body['avoidHighways'], true);
    expect(request.body['avoidTolls'], true);
    expect(s.request(6000), isNull);
    expect(s.install(request, link(request), 6200), isTrue);
    expect(s.connector, isNotNull);
    expect(s.current.cues.last.direction, Direction.merge);
    s.accept(GuideFix(request.end, 19000, 4, 8, 90), 19000);
    expect(s.connector, isNull);
    expect(s.at, closeTo(request.target, 2));
    expect(s.original.path, hasLength(5));
    expect(s.announcement(), contains('Retour'));
  });

  test('late, failed and canceled requests cannot replace the original', () {
    final s = journey();
    final pending = leave(s);
    s.accept(fix(0, 130, 9000), 9000);
    expect(s.install(pending, link(pending), 9000), isFalse);
    final b = journey();
    final bad = leave(b);
    expect(b.install(bad, b.original, 6001), isFalse);
    expect(b.failed, isTrue);
    expect(b.request(7000), isNull);
    final c = journey();
    final canceled = leave(c);
    c.cancel();
    expect(c.install(canceled, link(canceled), 7000), isFalse);
  });

  test('matching at a loop start and a crossing respects travel direction', () {
    final raw = geometry([
      for (final pt in [
        p(0, 0),
        p(0, 300),
        p(300, 300),
        p(300, 100),
        p(-100, 100),
        p(-100, 0),
        p(0, 0),
      ])
        pt.coordinates,
    ]);
    final s = GuideSession(GuideRoute.read(jsonDecode(prepareReplay(raw))));
    s.accept(fix(0, 0, 0), 0);
    expect(s.arrived, isFalse);
    s.accept(fix(0, 100, 5000), 5000);
    expect(s.at, closeTo(100, 1));
    s.accept(fix(0, 100, 50000, heading: 270), 50000);
    expect(s.at, greaterThan(1000));
    for (final t in [51000, 52000, 53000]) {
      s.accept(fix(0, 100, t, heading: 90), t);
      if (t < 53000) {
        expect(s.checkingDirection, isTrue);
        expect(s.announcement(), isNull);
      }
    }
    expect(s.wrongWay, isTrue);
  });

  testWidgets('on-device speech follows the GPS stream and stops on pause', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    const channel = MethodChannel('com.hollybike/guidance');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return ['prepare', 'speak'].contains(call.method) ? true : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final stream = StreamController<gps.Position>.broadcast(sync: true);
    final now = DateTime.now();
    void emit(int seconds, int north) {
      final pt = p(0, north);
      stream.add(
        gps.Position(
          longitude: pt.x,
          latitude: pt.y,
          timestamp: now.add(Duration(seconds: seconds)),
          accuracy: 4,
          altitude: 300,
          altitudeAccuracy: 1,
          heading: 0,
          headingAccuracy: 1,
          speed: 14,
          speedAccuracy: 1,
        ),
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        home: GuidancePage(
          title: 'Col du Granier',
          route: journey().original,
          positions: stream.stream,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('HORS CONNEXION'), findsOneWidget);
    expect(find.byTooltip('Retour au tracé'), findsNothing);
    await tester.tap(find.byTooltip('Activer la voix'));
    await tester.pump();
    expect(stream.hasListener, isTrue);
    expect(find.byTooltip('Désactiver la voix'), findsOneWidget);
    emit(-4, 150);
    emit(-3, 160);
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      calls.where(
        (c) => c.method == 'speak' && c.arguments.toString().contains('D 912'),
      ),
      hasLength(1),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(stream.hasListener, isFalse);
    expect(calls.last.method, 'stop');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    expect(calls.last.method, 'release');
    await stream.close();
  });

  for (final (name, width, height, scale) in [
    ('night', 390.0, 815.0, 1.0),
    ('day', 360.0, 740.0, 1.0),
    ('large', 320.0, 590.0, 1.6),
    ('wide', 740.0, 320.0, 1.0),
  ]) {
    testWidgets('guidance directions, detour and offline status · $name', (
      tester,
    ) async {
      final size = Size(width, height);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final s = journey();
      Future<void> render(int t) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: name == 'day' ? HollyTheme.light : HollyTheme.dark,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: RepaintBoundary(
                key: key,
                child: GuidePanel(
                  title: 'Vercors · Les gorges de la Bourne et le belvédère',
                  session: s,
                  day: name == 'day',
                  voice: true,
                  recalculate: true,
                  preparing: false,
                  now: t,
                  onVoice: () {},
                  onSun: () {},
                  onRecalculate: () {},
                  retry: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      s.accept(fix(0, 60, 0), 0);
      await render(0);
      expect(find.text('Tournez à droite'), findsOneWidget);
      await capture(tester, key, 'guide-$name');
      s.accept(fix(80, 100, 2000), 2000);
      s.accept(fix(110, 110, 4000), 4000);
      s.accept(fix(140, 110, 6000), 6000);
      final req = s.request(6000)!;
      await render(6000);
      expect(find.text('Calcul de la liaison'), findsOneWidget);
      s.install(req, link(req), 6100);
      await render(6100);
      expect(find.text('LIAISON'), findsOneWidget);
      await capture(tester, key, 'link-$name');
      await render(22000);
      expect(find.text('Consignes en attente'), findsOneWidget);
    });
  }
}
