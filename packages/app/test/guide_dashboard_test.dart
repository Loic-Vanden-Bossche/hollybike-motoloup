import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' as gps;
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_details.dart';
import 'package:hollybike/journey/navigation/guide_fuel.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/journey/navigation/guide_canvas.dart';
import 'package:hollybike/journey/navigation/guide_map.dart';
import 'package:hollybike/journey/navigation/guide_pin.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'crew_watch_test.dart' as club;
import 'event/visual_helpers.dart';
import 'guide_conditions_test.dart' as feed;

Location point(num north, [num east = 0]) =>
    Location(6 + east / 78627, 45 + north / 111195);

final route = GuideRoute.read({
  'points': [
    [...point(0).coordinates, 0],
    [...point(300).coordinates, 300],
    [...point(300, 140).coordinates, 440],
    [...point(370, 140).coordinates, 510],
    [...point(480, 250).coordinates, 666],
    [...point(19000, 250).coordinates, 19186],
  ],
  'navigation': {
    'marks': [
      {'at': 300, 'road': 'D 912'},
      {'at': 440, 'road': 'Route du col'},
    ],
  },
  'schedule': [
    {'meters': 5000, 'pause': 15, 'kind': 'fuel', 'name': 'Station du lac'},
    {'meters': 19186, 'kind': 'pause', 'name': 'Arrivée'},
  ],
});

GuideSession approach(num north) =>
    GuideSession(route)
      ..accept(GuideFix(point(north), feed.now, 3, 14, 0), feed.now);

class Pending implements GuideConditionsSource {
  final response = Completer<GuideConditions>();
  bool closed = false, weatherRequested = false;
  @override
  Future<GuideConditions> load(
    GuideSession session,
    int now, {
    required bool weather,
  }) {
    weatherRequested = weather;
    return response.future;
  }

  @override
  void close() => closed = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late GuideConditions conditions;
  setUpAll(() async {
    final service = GuideConditionsService(
      feed.TestBulletin([
        for (final (kind, at) in [('gravel', 215), ('closed', 6400)])
          {
            ...feed.notice(kind, at),
            'place': 'Route du Granier',
            'points': [route.point(at.toDouble()).coordinates],
          },
      ]),
      client: MockClient((r) async => feed.weatherResponse(r)),
    );
    conditions = await service.load(approach(60), feed.now, weather: true);
    service.close();
  });

  GuideScene scene(GuideSession session) => GuideScene.read(
    session,
    feed.now,
    crew: club.watch()
      ..connection(true)
      ..update(club.group(10, signals: const {3: ('mechanical', 9)}))
      ..receive(club.fix(3, 10, north: 140))
      ..receive(club.fix(2, 10, north: -20))
      ..receive(club.fix(6, 10, north: 300, east: 100)),
    conditions: conditions,
    weatherEnabled: true,
  );

  test(
    'moving groups keep the nearest anchor and protect individual duties',
    () {
      final nearest = point(100);
      final frame = GuideScene(
        pins: [
          GuidePin(point: nearest, kind: 'rider', label: 'AB'),
          GuidePin(point: point(103), kind: 'help', label: 'CD'),
          GuidePin(point: point(108), kind: 'rider', label: 'EF'),
          GuidePin(point: point(109), kind: 'lead', label: 'GH'),
          GuidePin(point: point(115), kind: 'rider', label: 'IJ'),
          GuidePin(point: point(116), kind: 'sweep', label: 'KL'),
          GuidePin(point: point(180), kind: 'rider', label: 'MN'),
          GuidePin(point: point(200), kind: 'weather', label: 'Neige'),
        ],
      );
      final pins = frame.movingPins(20, banner: 'Neige');
      expect(pins.first.point, same(nearest));
      expect(pins.map((p) => p.label), ['3', 'CD', 'GH', 'KL', 'MN', '']);
      expect(pins.last.kind, 'weather');
      expect(frame.movingPins(5), frame.pins);
    },
  );

  test('nearby road hazards, crew help, weather and stops share one route', () {
    final session = approach(60);
    final frame = scene(session);
    expect(frame.alerts.first.title, 'Gravillons');
    expect(frame.alerts[1].title, 'Problème mécanique');
    expect(frame.riders, hasLength(3));
    expect(frame.pins.where((p) => p.kind == 'help').single.mapLabel, 'CD');
    expect(
      frame.pins.where((p) => p.kind == 'traffic').first.mapLabel,
      'Gravillons',
    );
    expect(frame.stop?.label, 'Station du lac');
    expect(session.upcomingStops, hasLength(1));
    expect(frame.weather?.temperature, (14.3 + 13.7) / 2);
    expect(frame.eta, feed.now + (1377 + 900) * 1000);
    final lost = GuideScene.read(
      session,
      feed.now + 11000,
      conditions: conditions,
    );
    expect(lost.pins, isEmpty);
    expect(lost.trafficAvailable, isFalse);
    expect(lost.eta, isNull);
    final disabled = GuideScene.read(session, feed.now, conditions: conditions);
    expect(disabled.weather, isNull);
    expect(disabled.hazards.any((h) => h.weather), isFalse);
    expect(disabled.trafficAvailable, isTrue);
  });

  test(
    'turns override alerts and voice never repeats a warning on each fix',
    () {
      final session = approach(60);
      final frame = scene(session);
      final voice = GuideAnnouncements();
      expect(voice.next(session, frame, feed.now), contains('Gravillons'));
      expect(voice.next(session, frame, feed.now + 500), isNull);
      expect(
        voice.next(session, frame, feed.now + 8500),
        contains('mécanique'),
      );
      expect(voice.next(session, frame, feed.now + 11000), isNull);
      final next = feed.now + 12000;
      session.accept(GuideFix(point(160), next, 3, 14, 0), next);
      expect(voice.next(session, frame, next), contains('D 912'));
      expect(voice.next(session, frame, next + 1000), isNull);
      expect(voice.next(session, frame, next + 8000), isNull);
      final close = approach(270);
      final turns = GuideAnnouncements();
      expect(turns.next(close, frame, feed.now), contains('D 912'));
      expect(turns.next(close, frame, feed.now + 8000), isNull);
    },
  );

  test(
    'low fuel uses the current stage and never overrides a nearby hazard',
    () {
      final session = approach(60);
      final reading = GuideFuel.read(
        {
          'bike': {'tank': 18, 'reserve': 20},
          'reading': {'key': 'step:5', 'time': feed.now, 'limit': 26060},
          'consumption': 5,
        },
        'step:5',
        feed.now,
      );
      final frame = GuideScene.read(session, feed.now, fuel: reading);
      expect(frame.range, closeTo(26000, 1));
      expect(frame.beforeReserve, closeTo(6000, 1));
      expect(frame.alerts.first.title, 'Réserve en approche');
      expect(
        GuideScene.read(
          session,
          feed.now,
          conditions: conditions,
          fuel: reading,
        ).alerts.first.title,
        'Gravillons',
      );
      session.off = true;
      expect(GuideScene.read(session, feed.now, fuel: reading).range, isNull);
    },
  );

  testWidgets(
    'station search only receives fresh progress on the original stage',
    (t) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final stream = StreamController<gps.Position>.broadcast();
      final hints = <double?>[];
      final fix = club.myFix();
      var now = fix.timestamp;
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: GuidancePage(
            title: 'Tour du massif',
            route: GuideRoute.read({
              'points': [
                [...point(-120).coordinates, 0],
                [...point(300).coordinates, 420],
              ],
            }),
            clock: () => now,
            positions: stream.stream,
            onFuel: (_, at) async {
              hints.add(at);
              return null;
            },
          ),
        ),
      );
      await t.pump();
      stream.add(fix);
      await t.pump();
      final session = t.widget<GuidePanel>(find.byType(GuidePanel)).session;
      Future<void> stations() async {
        await t.tap(find.text('Trajet'));
        await t.pump();
        await t.tap(find.text('Stations'));
        await t.pumpAndSettle();
      }

      await stations();
      expect(hints.single, closeTo(120, .1));
      session.connector = route;
      await stations();
      session.connector = null;
      now = now.add(const Duration(seconds: 11));
      await stations();
      expect(hints.skip(1), [null, null]);
      await t.pumpWidget(const SizedBox());
      await stream.close();
    },
  );

  testWidgets(
    'each parked shortcut has its own destination and locks on movement',
    (t) async {
      final session = GuideSession(route);
      final opened = <GuideSection>[];
      Future<void> render(bool available) async {
        await t.pumpWidget(
          MaterialApp(
            home: GuidePanel(
              title: 'Tour du massif',
              scene: GuideScene(
                hasCrew: true,
                connected: true,
                trafficAvailable: available,
              ),
              session: session,
              now: feed.now,
              online: true,
              day: true,
              voice: false,
              preparing: false,
              recalculate: false,
              onVoice: () {},
              onSun: () {},
              retry: () {},
              onRecalculate: () {},
              onSection: opened.add,
            ),
          ),
        );
      }

      await render(false);
      for (final label in ['0 pilote', 'Météo +', 'Trafic indisponible']) {
        await t.tap(find.text(label));
      }
      expect(opened, [
        GuideSection.group,
        GuideSection.weather,
        GuideSection.traffic,
      ]);
      await render(true);
      expect(find.text('Aucun incident signalé'), findsOneWidget);
      expect(find.text('Trafic indisponible'), findsNothing);
      session.accept(GuideFix(point(60), feed.now, 3, 14, 0), feed.now);
      await render(true);
      await t.tap(find.text('Aucun incident signalé'));
      expect(opened, hasLength(3));
      expect(find.byTooltip('Retour au tracé'), findsNothing);
    },
  );

  testWidgets(
    'a road alert opens its own passage and moving restores the map',
    (t) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final stream = StreamController<gps.Position>.broadcast();
      final pending = Pending();
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: GuidancePage(
            title: 'Tour du massif',
            route: route,
            clock: () => DateTime.fromMillisecondsSinceEpoch(feed.now),
            conditions: () => pending,
            positions: stream.stream,
          ),
        ),
      );
      await t.pump();
      pending.response.complete(conditions);
      gps.Position sample(int offset, double speed) => gps.Position(
        latitude: 45,
        longitude: 6,
        timestamp: DateTime.fromMillisecondsSinceEpoch(feed.now + offset),
        accuracy: 3,
        altitude: 0,
        altitudeAccuracy: 1,
        heading: 0,
        headingAccuracy: 1,
        speed: speed,
        speedAccuracy: .2,
      );
      stream.add(sample(-1000, 0));
      await t.pumpAndSettle();
      await t.tap(find.text('Gravillons'));
      await t.pumpAndSettle();
      expect(find.text('Trafic routier'), findsOneWidget);
      await t.tap(find.textContaining('Voir au km 0,2'));
      await t.pumpAndSettle();
      expect(find.text('Prévision au passage'), findsOneWidget);
      expect(find.text('Radar des précipitations'), findsOneWidget);
      expect(stream.hasListener, isTrue);
      stream.add(sample(0, 12));
      await t.pumpAndSettle();
      expect(find.text('Prévision au passage'), findsNothing);
      expect(find.byType(GuideDetails), findsNothing);
      expect(find.text('Gravillons'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await stream.close();
    },
  );

  testWidgets('radar depends on the map, never on forecasting or GPS uploads', (
    t,
  ) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final stream = StreamController<gps.Position>.broadcast();
    final source = Pending();
    await t.pumpWidget(
      MaterialApp(
        home: GuidancePage(
          title: 'Tour du massif',
          route: route,
          positions: stream.stream,
          conditions: () => source,
          onlineMap: true,
        ),
      ),
    );
    await t.pump();
    GuidePanel panel() => t.widget<GuidePanel>(find.byType(GuidePanel));
    expect(panel().radar, isFalse);
    Future<void> tap(String label) async {
      await t.ensureVisible(find.text(label));
      await t.pump();
      await t.tap(find.text(label));
      await t.pump();
    }

    await tap('Trafic…');
    expect(find.text('Trafic routier'), findsOneWidget);
    expect(find.text('Météo sur le trajet'), findsNothing);
    await t.tap(find.byTooltip('Retour au guidage'));
    await t.pump();
    await tap('Météo +');
    expect(find.text('Trafic routier'), findsNothing);
    await tap('Radar des précipitations');
    expect(source.weatherRequested, isFalse);
    expect(t.widget<GuideDetails>(find.byType(GuideDetails)).radar, isTrue);
    await t.tap(find.byTooltip('Retour au guidage'));
    await t.pump();
    expect(panel().radar, isTrue);
    await tap('Trajet');
    await tap('Carte en relief');
    expect(t.widget<GuideDetails>(find.byType(GuideDetails)).radar, isFalse);
    await t.pumpWidget(const SizedBox());
    await stream.close();
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets(
    'weather requires consent, pending requests close and movement locks details',
    (t) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final stream = StreamController<gps.Position>.broadcast();
      final requests = <Pending>[];
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: GuidancePage(
            title: 'Tour du massif',
            route: route,
            positions: stream.stream,
            conditions: () {
              final source = Pending();
              requests.add(source);
              return source;
            },
            onFuel: (_, _) async => null,
            onGroup: () {},
          ),
        ),
      );
      await t.pump();
      expect(requests.single.weatherRequested, isFalse);
      stream.add(club.myFix(age: 2));
      await t.pump();
      await t.tap(find.text('Trajet'));
      await t.pump();
      expect(find.text('Stations'), findsOneWidget);
      expect(find.text('Mon groupe'), findsOneWidget);
      await t.tap(find.text('Météo sur le trajet'));
      await t.pump();
      expect(requests.first.closed, isTrue);
      expect(requests.last.weatherRequested, isTrue);
      requests.first.response.complete(conditions);
      await t.pump();
      expect(find.text('Prévisions en cours…'), findsOneWidget);
      stream.add(club.myFix(speed: 12, age: 1));
      await t.pump();
      expect(find.byType(GuideDetails), findsNothing);
      expect(find.text('Trajet'), findsNothing);
      expect(find.byTooltip('Activer la voix'), findsOneWidget);
      // A stream error does not imply the bike has stopped.
      stream.addError(StateError('GPS unavailable'));
      await t.pump();
      expect(find.text('GPS indisponible'), findsOneWidget);
      expect(find.text('Trajet'), findsNothing);
      await t.pump();
      expect(find.byType(GuideDetails), findsNothing);
      stream.add(club.myFix());
      await t.pump();
      expect(find.text('Tournez à droite'), findsOneWidget);
      await t.tap(find.text('Trajet'));
      await t.pump();
      expect(find.byType(GuideDetails), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      expect(requests.last.closed, isTrue);
      requests.last.response.complete(conditions);
      await t.pump();
      await stream.close();
    },
  );

  testWidgets(
    'resuming a cancelled weather opt-in does not reuse traffic alone',
    (t) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final now = DateTime.now().millisecondsSinceEpoch;
      final service = GuideConditionsService(
        feed.TestBulletin([
          feed.notice('gravel', 5000),
        ], age: (feed.now - now) ~/ 1000),
      );
      final report = await t.runAsync(
        () => service.load(GuideSession(route), now, weather: false),
      );
      service.close();
      expect(report!.refreshDue(GuideSession(route), now), isFalse);
      final requests = <Pending>[];
      final stream = StreamController<gps.Position>.broadcast();
      await t.pumpWidget(
        MaterialApp(
          home: GuidancePage(
            title: 'Tour du massif',
            route: route,
            positions: stream.stream,
            conditions: () {
              final source = Pending();
              requests.add(source);
              return source;
            },
          ),
        ),
      );
      await t.pump();
      requests.single.response.complete(report);
      await t.pump();
      await t.tap(find.text('Trajet'));
      await t.pump();
      await t.tap(find.text('Météo sur le trajet'));
      await t.pump();
      expect(requests, hasLength(2));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      expect(requests.last.closed, isTrue);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(requests, hasLength(3));
      expect(requests.last.weatherRequested, isTrue);
      await t.pumpWidget(const SizedBox());
      await stream.close();
    },
  );

  for (final size in [const Size(320, 590), const Size(720, 340)]) {
    testWidgets('parked controls have room for enlarged text at $size', (
      t,
    ) async {
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      addTearDown(t.view.reset);
      final session = GuideSession(route)
        ..accept(GuideFix(point(60), feed.now, 3, 0, 0), feed.now);
      final actions = <String>[];
      final key = GlobalKey();
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              padding: const EdgeInsets.only(top: 24, bottom: 32),
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: RepaintBoundary(
              key: key,
              child: GuidePanel(
                title: 'Traversée de la Chartreuse',
                scene: scene(session),
                session: session,
                day: false,
                voice: false,
                recalculate: false,
                preparing: false,
                now: feed.now,
                onVoice: () => actions.add('Voix'),
                onSun: () {},
                onRecalculate: () => actions.add('Recalcul'),
                onDetails: () => actions.add('Trajet'),
                retry: () {},
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      for (final label in ['Voix', 'Recalcul', 'Trajet', 'Désactivé']) {
        final text = find.text(label);
        final button = find.ancestor(
          of: text,
          matching: find.byType(TextButton),
        );
        final textBox = t.getRect(text);
        final buttonBox = t.getRect(button);
        expect(buttonBox.deflate(3).intersect(textBox), textBox);
        expect(text.hitTestable(), findsOneWidget);
      }
      await capture(
        t,
        key,
        size.width < 400 ? 'commandes-gps-compact' : 'commandes-gps-paysage',
      );
      for (final label in ['Voix', 'Recalcul', 'Trajet']) {
        await t.tap(find.text(label));
      }
      expect(actions, ['Voix', 'Recalcul', 'Trajet']);
      expect(t.takeException(), isNull);
    });
  }

  for (final size in [
    const Size(480, 320),
    const Size(540, 368),
    const Size(320, 480),
    const Size(740, 330),
  ]) {
    testWidgets(
      'a local route leaves readable distances and full touch targets at $size',
      (t) async {
        t.view
          ..devicePixelRatio = 1
          ..physicalSize = size;
        addTearDown(t.view.reset);
        const safe = EdgeInsets.only(top: 24, bottom: 32);
        final session = GuideSession(route)
          ..accept(GuideFix(point(60), feed.now, 3, 0, 0), feed.now);
        const street = 'Avenue du Général de Gaulle, Saint-Paul-de-Varces';
        final key = GlobalKey();
        final tapped = <GuideSection>[];
        Future<void> render({Widget? feedback}) async {
          await t.pumpWidget(
            MaterialApp(
              theme: HollyTheme.club(Brightness.dark, {
                'accent': '#48dcc8',
                'action': '#fa935d',
              }),
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  padding: safe,
                  textScaler: const TextScaler.linear(2),
                  disableAnimations: true,
                ),
                child: RepaintBoundary(
                  key: key,
                  child: GuidePanel(
                    title: 'Traversée de la Chartreuse',
                    scene: GuideScene(
                      hasCrew: true,
                      connected: true,
                      alerts: [
                        if (feedback == null)
                          const GuideAlert(
                            'road',
                            'Gravillons',
                            street,
                            Icons.warning_amber_rounded,
                            distance: 150,
                            urgent: true,
                          ),
                      ],
                    ),
                    banner: feedback,
                    session: session,
                    day: false,
                    voice: true,
                    recalculate: false,
                    preparing: false,
                    online: true,
                    now: feed.now,
                    onVoice: () {},
                    onSun: () {},
                    onRecalculate: () {},
                    onDetails: () {},
                    retry: () {},
                    onSection: tapped.add,
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
        }

        await render();
        final suffix = size.width.toInt();
        await capture(t, key, 'arret-$suffix');
        final clear = t
            .widget<GuideCanvas>(find.byType(GuideCanvas))
            .insets
            .deflateRect(Offset.zero & size);
        expect(clear.shortestSide, greaterThanOrEqualTo(120));
        for (final label in [
          '240 m',
          'Tournez à droite',
          'TRACÉ LOCAL',
          'Gravillons',
          'Recalcul',
          'Trajet',
          'Météo +',
          'Trafic indisponible',
        ]) {
          final bounds = t.getRect(find.text(label));
          expect(clear.overlaps(bounds), isFalse, reason: label);
          expect(
            safe.deflateRect(Offset.zero & size).contains(bounds.center),
            isTrue,
            reason: label,
          );
        }
        expect(t.getRect(find.text('240 m')).height, greaterThanOrEqualTo(22));
        expect(
          t.getRect(find.text('Gravillons')).height,
          greaterThanOrEqualTo(14),
        );
        expect(find.text(street), findsOneWidget);
        for (final label in [
          'Voix',
          'Recalcul',
          'Trajet',
          'Météo +',
          'Trafic indisponible',
        ]) {
          final tap = find
              .ancestor(of: find.text(label), matching: find.byType(InkWell))
              .first;
          expect(
            t.getRect(tap).shortestSide,
            greaterThanOrEqualTo(48),
            reason: label,
          );
        }
        await t.tap(find.text('Trafic indisponible'));
        expect(tapped, [GuideSection.traffic]);
        var undone = false;
        await render(
          feedback: GuideFeedbackBanner(
            message: 'Pause essence ajoutée',
            detail: 'Retour au km 12,5',
            day: false,
            onUndo: () => undone = true,
          ),
        );
        await capture(t, key, 'pause-$suffix');
        final undo = find.widgetWithText(TextButton, 'Annuler');
        expect(t.getRect(undo).shortestSide, greaterThanOrEqualTo(48));
        await t.tap(undo);
        expect(undone, isTrue);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'trip shortcuts stay distinct and the voice menu can repeat a turn',
    (t) async {
      const size = Size(390, 844);
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      addTearDown(t.view.reset);
      final now = DateTime.now().millisecondsSinceEpoch;
      final session = GuideSession(route)
        ..accept(GuideFix(point(60), now, 3, 0, 0), now);
      final key = GlobalKey();
      int repeat = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: RepaintBoundary(
            key: key,
            child: GuideDetails(
              scene: scene(session),
              session: session,
              theme: HollyTheme.dark,
              online: true,
              onlineMap: true,
              onClose: () {},
              onRefresh: () {},
              onRadar: (_) {},
              onMap: (_) {},
              onWeather: (_) {},
              onFuel: () {},
              onGroup: () {},
              onRepeat: () => repeat++,
              onOptions: (_) {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.getRect(find.text('Mon groupe')).bottom,
        lessThan(t.getRect(find.text('Stations')).top),
      );
      await capture(t, key, 'ride-trajet');
      final voice = find.text('Voix et intercom');
      await t.scrollUntilVisible(voice, 180);
      await t.pumpAndSettle();
      await t.tap(voice);
      await t.pumpAndSettle();
      await Scrollable.ensureVisible(t.element(voice), alignment: .08);
      await t.pumpAndSettle();
      await capture(t, key, 'ride-voix');
      await t.tap(find.text('Répéter la consigne'));
      expect(repeat, 1);
      expect(t.takeException(), isNull);
    },
  );

  for (final (name, width, height, scale) in [
    ('jour', 390.0, 815.0, 1.0),
    ('nuit', 390.0, 815.0, 1.0),
    ('club', 390.0, 815.0, 1.0),
    ('compact', 320.0, 590.0, 1.6),
    ('paysage', 740.0, 320.0, 1.0),
    ('encoche', 720.0, 336.0, 1.4),
  ]) {
    testWidgets('group guidance with traffic and weather · $name', (t) async {
      final size = Size(width, height);
      final safe = name == 'encoche'
          ? const EdgeInsets.fromLTRB(44, 0, 20, 24)
          : EdgeInsets.zero;
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final key = GlobalKey();
      final session = approach(60), day = name != 'nuit';
      final theme = name == 'club'
          ? HollyTheme.club(Brightness.light, {
              'accent': '#612488',
              'action': '#b1284d',
            })
          : day
          ? HollyTheme.light
          : HollyTheme.dark;
      final frame = scene(session);
      Future<void> render(Widget page) async {
        await t.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                padding: safe,
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: RepaintBoundary(key: key, child: page),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await render(
        GuidePanel(
          title: 'Traversée de la Chartreuse',
          scene: frame,
          online: true,
          onlineMap: true,
          session: session,
          day: day,
          voice: true,
          recalculate: false,
          preparing: false,
          now: feed.now,
          onVoice: () {},
          onSun: () {},
          onRecalculate: () {},
          onDetails: () {},
          retry: () {},
        ),
      );
      expect(find.text('PUIS'), findsOneWidget);
      expect(find.text('Gravillons'), findsOneWidget);
      expect(find.text('3 pilotes'), findsOneWidget);
      expect(find.text('14 °C'), findsOneWidget);
      expect(find.text('Trafic · 2'), findsOneWidget);
      if (name == 'club') {
        final colors = theme.colorScheme;
        final alert = find.text('Gravillons');
        expect(t.widget<Text>(alert).style?.color, colors.onCopper);
        final banner = find
            .ancestor(of: alert, matching: find.byType(Material))
            .first;
        expect(t.widget<Material>(banner).color, colors.copper);
        expect(
          t.widget<Text>(find.text('Tournez à droite')).style?.color,
          colors.onSecondary,
        );
      }
      final map = t.widget<GuideMap>(find.byType(GuideMap));
      final bounds = Offset.zero & size;
      expect(t.getRect(find.byType(GuideMap)), bounds);
      expect(t.getRect(find.byType(GuideCanvas)), bounds);
      final clear = map.insets.deflateRect(bounds);
      expect(clear.shortestSide, greaterThan(185));
      expect(clear.intersect(safe.deflateRect(bounds)), clear);
      for (final text in [
        'Tournez à droite',
        'Gravillons',
        '14 °C',
        'RESTANT',
      ]) {
        final box = t.getRect(find.text(text));
        expect(safe.deflateRect(bounds).contains(box.center), isTrue);
        expect(clear.overlaps(box), isFalse);
      }
      expect(find.byTooltip('Désactiver la voix'), findsOneWidget);
      final encoder = GuideMapFrames();
      final data = encoder.next(map, reduced: true);
      expect(data['turn'], session.current.point(session.next.at).coordinates);
      expect(data['direction'], 'right');
      expect(data['insets'], [
        map.insets.left,
        map.insets.top,
        map.insets.right,
        map.insets.bottom,
      ]);
      expect(data['route'], isNotEmpty);
      final nextFrame = encoder.next(map, reduced: true);
      expect(nextFrame.containsKey('route'), isFalse);
      expect(nextFrame['pins'].toString(), isNot(contains('Gravillons')));
      expect(map.pins.firstWhere((p) => p.kind == 'traffic').label, isEmpty);
      expect(nextFrame['pins'].toString(), isNot(contains('Camille')));
      await capture(t, key, 'navigation-$name');
      await render(
        GuideDetails(
          scene: frame,
          session: session,
          theme: theme,
          online: true,
          onlineMap: true,
          onClose: () {},
          onRefresh: () {},
          onWeather: (_) {},
          onRadar: (_) {},
          onMap: (_) {},
          onFuel: () {},
          onGroup: () {},
        ),
      );
      await capture(t, key, 'trajet-$name');
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  }
}
