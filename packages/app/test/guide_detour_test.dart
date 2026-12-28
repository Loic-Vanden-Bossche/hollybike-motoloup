import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' as gps;
import 'package:hollybike/fuel/fuel_selection.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/navigation/guide_canvas.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_detour.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:material_ui/material_ui.dart';

import 'crew_watch_test.dart' as club;
import 'guide_dashboard_test.dart' show point;

GuideRoute plan({bool overlap = false}) => GuideRoute.read({
  'points': [
    for (final m in [0, 1000, 3000]) [...point(m).coordinates, m],
  ],
  'navigation': {
    'avoidHighways': true,
    'marks': [
      {'at': 930, 'road': 'Raccourci'},
      {'at': 1900, 'road': 'D 95'},
    ],
  },
  'schedule': [
    if (overlap) {'meters': 1200, 'pause': 15},
    {'meters': 2500, 'pause': 10, 'arrival': 180, 'name': 'Lac'},
    {'meters': 3000, 'arrival': 816},
  ],
});

FuelSelection choice({
  double entry = 500,
  double exit = 1500,
  double east = 200,
}) => FuelSelection(
  name: 'Station de test',
  entry: entry,
  exit: exit,
  point: point(1000, east).coordinates,
  route: {
    'shape': [
      point(500).coordinates,
      point(500, 200).coordinates,
      point(1500, 200).coordinates,
      point(1500).coordinates,
    ],
    'meters': 1400,
    'seconds': 160,
    'toPumpMeters': 700,
    'extraSeconds': 88,
    'extraMeters': 400,
  },
);

void main() {
  for (final speed in [0.0, 12.0]) {
    testWidgets(
      'a station passed from Ride is only attached at rest (speed $speed)',
      (t) async {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        final positions = StreamController<gps.Position>.broadcast();
        final original = plan();
        final stop = GuideDetour.prepare((original, choice()));
        await t.pumpWidget(
          MaterialApp(
            home: GuidancePage(
              title: 'Trajet',
              route: original,
              positions: positions.stream,
              initialStop: stop,
            ),
          ),
        );
        await t.pump();
        final session = t.widget<GuidePanel>(find.byType(GuidePanel)).session;
        expect(session.detour, isNull);
        positions.add(club.myFix(speed: speed));
        await t.pump();
        expect(session.detour, speed == 0 ? same(stop) : isNull);
        await t.pumpWidget(const SizedBox());
        await positions.close();
      },
    );
  }

  test('one local fuel stop, timed legs, then restore the exact plan after the join', () {
    final original = plan();
    final rider = GuideSession(original), other = GuideSession(original);
    final stop = GuideDetour.prepare((original, choice()));
    var now = 0;
    void sample(num north, num east, {double speed = 0, double course = -1}) {
      now += 9000;
      expect(
        rider.accept(GuideFix(point(north, east), now, 3, speed, course), now),
        isTrue,
      );
    }

    sample(300, 0);
    expect(rider.addStop(stop, now), isTrue);
    expect(rider.addStop(stop, now), isFalse);
    expect(rider.current.avoidHighways, isTrue);
    expect(other.current, same(original));
    expect(rider.original, same(original));
    expect(original.length, 3000);
    expect(rider.current.length, closeTo(3400, 1));
    expect(guideSeconds(rider.current, 0, rider.current.length), 904);
    expect(rider.current.cues.map((m) => m.road), isNot(contains('Raccourci')));
    expect(rider.upcomingStops.map((s) => s.label), ['Station de test', 'Lac']);
    expect(GuideScene.read(rider, now).pins.single.kind, 'fuel');
    sample(490, 0);
    sample(500, 190);
    sample(990, 200);
    expect(rider.at, closeTo(1190, 1));
    expect(rider.removeStop(), isFalse);
    sample(1000, 200);
    rider.suspend();
    sample(1000, 200);
    expect(rider.current, same(stop.route));
    sample(1490, 200);
    expect(rider.detour, isNotNull);
    sample(1500, 0);
    expect(rider.current, same(original));
    expect(rider.detour, isNull);
    expect(rider.at, closeTo(1500, 1));
    expect(rider.fuelDistance, closeTo(1900, 1));
    expect(rider.upcomingStops.single.label, 'Lac');
    sample(1550, 0, speed: 10, course: 0);
    expect(rider.next.road, 'D 95');
    expect(rider.remaining, closeTo(1450, 1));
  });

  test(
    'refuse a stale, moving, passed, disconnected or overlapping detour',
    () {
      final route = plan(), rider = GuideSession(route);
      final stop = GuideDetour.prepare((route, choice()));
      expect(rider.addStop(stop, 0), isFalse);
      rider.accept(GuideFix(point(100), 0, 3, 10, 0), 0);
      expect(rider.addStop(stop, 0), isFalse);
      rider.accept(GuideFix(point(100), 2000, 3, 0, 0), 2000);
      expect(rider.addStop(stop, 13000), isFalse);
      rider.accept(GuideFix(point(700), 18000, 3, 0, 0), 18000);
      expect(rider.addStop(stop, 18000), isFalse);
      expect(rider.current, same(route));
      for (final input in [
        (route, choice(exit: 1900)),
        (route, choice(entry: double.nan)),
        (route, choice(east: 1000)),
        (plan(overlap: true), choice()),
      ]) {
        expect(() => GuideDetour.prepare(input), throwsFormatException);
      }
    },
  );

  test(
    'undo at a standstill waits for GPS and preserves the initial schedule',
    () {
      final route = plan(), rider = GuideSession(route);
      rider.accept(GuideFix(point(400), 0, 3, 0, 0), 0);
      expect(rider.addStop(GuideDetour.prepare((route, choice())), 0), isTrue);
      expect(rider.removeStop(), isTrue);
      expect(rider.awaitingFix, isTrue);
      expect(rider.announcement(), isNull);
      rider.accept(GuideFix(point(400), 1000, 3, 0, 0), 1000);
      expect(rider.next.road, 'Raccourci');
      expect(rider.upcomingStops.single.label, 'Lac');
      expect(guideSeconds(rider.current, 0, rider.current.length), 816);
    },
  );

  for (final (size, textScale) in [
    (const Size(393, 820), 1.0),
    (const Size(720, 340), 2.0),
  ]) {
    testWidgets('fuel confirmation leaves GPS controls usable at $size', (
      t,
    ) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      addTearDown(t.view.reset);
      final stream = StreamController<gps.Position>.broadcast();
      final original = plan();
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              padding: const EdgeInsets.only(top: 24, bottom: 32),
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: GuidancePage(
              title: 'Tour du lac',
              route: original,
              positions: stream.stream,
              onFuel: (_, _) async => choice(),
            ),
          ),
        ),
      );
      await t.pump();
      stream.add(club.myFix());
      await t.pump();
      final trip = find.text('Trajet');
      final voice = find.byTooltip('Activer la voix');
      final tripRect = t.getRect(trip);
      final cameraInsets = t
          .widget<GuideCanvas>(find.byType(GuideCanvas))
          .insets;

      await t.tap(trip);
      await t.pumpAndSettle();
      final station = find.text('Stations');
      await t.ensureVisible(station);
      await t.tap(station);
      for (
        var attempt = 0;
        attempt < 100 && find.byType(GuideFeedbackBanner).evaluate().isEmpty;
        attempt++
      ) {
        await t.pump();
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      await t.pumpAndSettle();

      final feedback = find.byType(GuideFeedbackBanner);
      expect(
        t.widget<GuideFeedbackBanner>(feedback).message,
        'Pause essence ajoutée',
      );
      expect(
        t.widget<GuideFeedbackBanner>(feedback).detail,
        'Retour au km 1,5',
      );
      expect(find.byType(SnackBar), findsNothing);
      expect(t.getRect(trip), tripRect);
      expect(
        t.widget<GuideCanvas>(find.byType(GuideCanvas)).insets,
        cameraInsets,
      );
      expect(t.getRect(feedback).overlaps(tripRect), isFalse);
      expect(trip.hitTestable(), findsOneWidget);
      expect(voice.hitTestable(), findsOneWidget);

      final session = t.widget<GuidePanel>(find.byType(GuidePanel)).session;
      expect(session.detour, isNotNull);
      if (size.width < size.height) {
        await t.tap(find.text('Annuler').hitTestable());
        await t.pump();
        expect(session.current, same(original));
        expect(session.detour, isNull);
        expect(
          t.widget<GuideFeedbackBanner>(feedback).message,
          'Pause annulée · Trajet initial rétabli',
        );
        await t.pump(const Duration(seconds: 4));
        expect(feedback, findsNothing);
        expect(trip.hitTestable(), findsOneWidget);
      } else {
        expect(find.text('Annuler').hitTestable(), findsOneWidget);
        stream.add(club.myFix(speed: 12));
        await t.pumpAndSettle();
        expect(find.text('Annuler'), findsNothing);
        expect(feedback, findsNothing);
        expect(session.detour, isNotNull);
        expect(find.byTooltip('Activer la voix').hitTestable(), findsOneWidget);
      }
      expect(t.takeException(), isNull);

      await t.pumpWidget(const SizedBox());
      await stream.close();
    });
  }

  testWidgets(
    'a moving fix dismisses the station picker without suspending guidance',
    (t) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final stream = StreamController<gps.Position>.broadcast();
      final route = plan();
      await t.pumpWidget(
        MaterialApp(
          home: GuidancePage(
            title: 'Tour du lac',
            route: route,
            positions: stream.stream,
            onFuel: (tool, at) {
              expect(at, closeTo(0, 1));
              return Navigator.of(tool).push<FuelSelection>(
                MaterialPageRoute(
                  builder: (_) => const Scaffold(body: Text('Choix station')),
                ),
              );
            },
          ),
        ),
      );
      await t.pump();
      stream.add(club.myFix(age: 2));
      await t.pump();
      await t.tap(find.text('Trajet'));
      await t.pump();
      await t.tap(find.text('Stations'));
      await t.pumpAndSettle();
      expect(find.text('Choix station'), findsOneWidget);
      expect(stream.hasListener, isTrue);
      stream.add(club.myFix(speed: 12));
      await t.pumpAndSettle();
      expect(find.text('Choix station'), findsNothing);
      final session = t.widget<GuidePanel>(find.byType(GuidePanel)).session;
      expect(session.current, same(route));
      expect(session.moving, isTrue);
      expect(find.text('Trajet'), findsNothing);
      await t.pumpWidget(const SizedBox());
      await stream.close();
    },
  );
}
