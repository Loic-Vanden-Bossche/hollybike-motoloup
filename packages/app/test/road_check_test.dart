import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/journey/conditions/detour.dart';
import 'package:hollybike/journey/conditions/passage.dart';
import 'package:hollybike/journey/conditions/road_check.dart';
import 'package:hollybike/journey/conditions/road_check_page.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:hollybike/weather/widgets/radar_screen.dart';
import 'package:hollybike/weather/widgets/route_weather_screen.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

final date = DateTime.utc(2027, 5, 15, 9);
final now = date.millisecondsSinceEpoch ~/ 1000;
const line = <Point>[
  [6.1, 45.30],
  [6.1, 45.36],
  [6.1, 45.43],
];
const bypass = <Point>[
  [6.1, 45.30],
  [6.11, 45.32],
  [6.14, 45.34],
  [6.15, 45.365],
  [6.145, 45.38],
  [6.157, 45.39],
  [6.13, 45.405],
  [6.1, 45.43],
];

Data track([List<Point> path = line]) => jsonDecode(
  prepareReplay(
    geometry(path, properties: {'avoidTolls': true, 'avoidHighways': true}),
  ),
);

Data journey([Data? input]) => RouteWeather.singleTrack(
  input ?? track(),
  'Traversée de la Maurienne',
  date,
  1800,
);

Data notice({String kind = 'winter', Point point = const [6.1, 45.35]}) => {
  'kind': kind,
  'points': [point],
  'start': now - 86400,
  'end': now + 86400,
  'updated': now - 86400,
  'place': 'D213 · La Léchère',
  'details': 'Le col de la Madeleine est fermé pour la saison hivernale.',
};

Data feed([List<Data>? notices]) => {
  'published': now - 240,
  'notices': notices ?? [notice()],
};

Data hours(
  int time, {
  double temp = 14,
  int gust = 35,
  int code = 1,
  int rain = 0,
}) => {
  'time': [time ~/ 3600 * 3600, (time ~/ 3600 + 1) * 3600],
  'weather_code': [code, code],
  'temperature_2m': [temp, temp],
  'wind_gusts_10m': [0, gust],
  'precipitation': [0, rain],
};

RoadReport fixture() {
  final plan = journey();
  for (final (i, s) in (plan['stops'] as List).indexed) {
    s['hours'] = hours(now + s['seconds'] as int, gust: i == 2 ? 78 : 32);
  }
  return analyzeRoad((plan, feed(), now));
}

Future<Data> bypassLeg(Data request) async => {
  'shape': bypass,
  'seconds': 2220,
  'junctions': [
    {'index': 3, 'road': 'D76', 'roundabout': false},
  ],
};

RoadReport variant(RoadReport input) {
  final diversion = Diversion.forAlert(input, input.alerts.first);
  final path = diversion.splice({'shape': bypass, 'seconds': 2220});
  final plan = journey(path);
  for (final s in plan['stops']) {
    s['hours'] = hours(now + s['seconds'] as int);
  }
  return analyzeRoad((plan, feed(), now));
}

void main() {
  loadVisualFonts();

  test('matches the passage on a sparse segment and ignores other roads and inactive restrictions', () {
    final report = analyzeRoad((
      journey(),
      feed([
        notice(),
        notice(point: [6.2, 45.35]),
        {...notice(), 'end': now + 10},
        {...notice(), 'start': now + 1750},
      ]),
      now,
    ));
    final alert = report.alerts.single;
    expect(alert.at, closeTo(5560, 10));
    expect(alert.passage, closeTo(now + 692, 2));
    expect(alert.date, now - 86400);
    expect(alert.blocking, isTrue);
    expect(report.forecasts, 0);
    expect(report.partial, isTrue);
  });

  test('a closure on the return pass counts and no route bridges unrelated GPX stages', () {
    final loop = track([...line, ...line.reversed.skip(1)]);
    final report = analyzeRoad((
      journey(loop),
      feed([
        {...notice(), 'start': now + 900},
      ]),
      now,
    ));
    expect(report.alerts.single.at, greaterThan(20000));
    final details = EventDetails.empty().copyWith(
      journeySteps: [
        for (final id in [1, 2])
          EventJourneyStep(
            id: id,
            name: null,
            position: id,
            isCurrent: id == 1,
            journeyId: id,
            journey: MinimalJourney.fromJson({'id': id}),
          ),
      ],
    );
    final plan = RouteWeather.timetable(
      details.copyWith(event: details.event.copyWith(startDate: date)),
      [
        track(),
        track([
          [6.1, 45.6],
          [6.1, 45.7],
        ]),
      ],
      navigation: true,
    );
    final gap = analyzeRoad((
      plan,
      feed([
        notice(point: [6.1, 45.51]),
      ]),
      now,
    ));
    expect(gap.alerts, isEmpty);
  });

  test('roadbook pauses shift arrival and are preserved when routing around a closure', () {
    final path = track();
    final List points = path['points'];
    path['schedule'] = [
      for (final (i, p) in points.indexed)
        {
          'name': 'Stop $i',
          'pause': i == 1 ? 20 : 0,
          'meters': p[2],
          'arrival': [0, 600, 2700][i],
          'departure': [0, 1800, 2700][i],
        },
    ];
    final data = feed([
      notice(point: [6.1, 45.395]),
    ]);
    final report = analyzeRoad((journey(path), data, now));
    final alert = report.alerts.single;
    expect(alert.passage, closeTo(now + 2250, 1));
    final leg = Diversion.forAlert(report, alert);
    expect(leg.request['start'], line[1]);
    expect(leg.request['avoidTolls'], true);
    expect(leg.request['avoidHighways'], true);
    final newPath = leg.splice({
      'shape': [
        line[1],
        [6.14, 45.39],
        line[2],
      ],
      'seconds': 1200,
    });
    expect(stageSeconds(newPath), 3000);
    expect(GuideRoute.read(newPath).stops.single, points[1][2]);
    expect(stageSeconds(path), 2700);
  });

  test('hour ending at 10 covers the UTC passage, including all weather warnings and missing fields', () {
    final plan = journey();
    final List stops = plan['stops'];
    stops[0]['hours'] = hours(now, gust: 60, temp: 2);
    stops[1]['hours'] = hours(now, code: 95);
    stops[2]['hours'] = hours(now, code: 75)..remove('temperature_2m');
    stops[3]['hours'] = hours(now, rain: 8);
    final result = analyzeRoad((plan, feed(), now + 3700));
    expect(result.published, isNull);
    expect(result.forecasts, 3);
    expect(result.alerts.map((a) => a.title), [
      'Risque de gel · Fortes rafales',
      'Orage',
      'Neige',
      'Forte pluie',
    ]);
    expect(result.alerts.last.date, now + 3600);
  });

  test('weather outages leave traffic visible and missing bulletins never imply an open road', () async {
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final meteo = RouteWeather(MockClient((_) async => http.Response('', 503)));
    final plan = journey()..['start'] = ts;
    final live = {
      'published': ts,
      'notices': [
        {...notice(), 'start': ts - 100, 'end': null},
      ],
    };
    final report = await inspectRoad(plan, meteo, () async => live);
    expect(report.alerts.single.blocking, isTrue);
    expect(report.forecasts, 0);
    final missing = await inspectRoad(
      plan,
      meteo,
      () async => throw Exception(),
    );
    expect(missing.partial, isTrue);
    expect(missing.published, isNull);
  });

  test('rechecks the alternative after routing, preserves cues and refuses a second closure or an unchanged road', () async {
    final report = fixture();
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final meteo = RouteWeather(MockClient((_) async => http.Response('', 503)));
    Future<Detour> attempt(Leg next, List<Data> events) => findDetour(
      report,
      report.alerts.first,
      next,
      meteo,
      () async => {'published': ts, 'notices': events},
    );
    final result = await attempt(bypassLeg, [notice()]);
    expect(result.extraSeconds, 420);
    final guide = GuideRoute.read(result.report.stages.single.track);
    expect(guide.cues.any((c) => c.road == 'D76'), isTrue);
    expect(guide.avoidTolls, isTrue);
    expect(result.report.alerts, isEmpty);
    await expectLater(
      attempt(bypassLeg, [notice(), notice(point: bypass[3])]),
      throwsFormatException,
    );
    await expectLater(
      attempt((_) async => {'shape': line, 'seconds': 1800}, [
        notice(point: [7, 44]),
      ]),
      throwsFormatException,
    );
  });

  test('public forecast batches see only route samples and a stronger gust remains visible without traffic', () async {
    final start = DateTime.now().toUtc().add(const Duration(hours: 2));
    final hour = ((start.millisecondsSinceEpoch ~/ 1000 + 3599) ~/ 3600) * 3600;
    final details = EventDetails.empty();
    final planned = details.copyWith(
      event: details.event.copyWith(
        startDate: start,
        endDate: start.add(const Duration(minutes: 30)),
      ),
      currentJourney: MinimalJourney.fromJson({
        'id': 42,
        'file': 'https://example.invalid/path?signature=private',
      }),
    );
    final weather = RouteWeather(
      MockClient((request) async {
        if (request.url.host == 'example.invalid') {
          return http.Response(geometry(line), 200);
        }
        expect(request.url.host, 'api.open-meteo.com');
        expect(request.url.toString(), isNot(contains('private')));
        expect(
          request.url.queryParameters['hourly'],
          contains('wind_gusts_10m'),
        );
        expect(request.headers.containsKey('authorization'), isFalse);
        return http.Response(
          jsonEncode([
            for (final gust in [30, 65, 90, 35])
              {
                'hourly': {
                  'time': [hour - 3600, hour, hour + 3600],
                  'weather_code': [0, 0, 0],
                  'wind_gusts_10m': [gust, gust, gust],
                  'temperature_2m': [9, 10, 11],
                  'precipitation': [0, 0, 0],
                },
              },
          ]),
          200,
        );
      }),
    );
    final plan = await weather.itinerary(planned, navigation: true);
    final checked = await inspectRoad(plan, weather, () async => null);
    expect(checked.partial, isTrue);
    expect(checked.forecasts, 4);
    expect(checked.alerts, hasLength(2));
    expect(checked.alerts.last.details, contains('90 km/h'));
  });

  test(
    'motorcycle hazards and traffic allow the existing pre-ride diversion',
    () {
      for (final kind in [
        'animals',
        'gravel',
        'oil',
        'slow',
        'congestion',
        'accident',
      ]) {
        final report = analyzeRoad((
          journey(),
          feed([notice(kind: kind)]),
          now,
        ));
        final alert = report.alerts.single;
        expect(alert.notice!.canDetour, isTrue);
        expect(
          Diversion.forAlert(report, alert).request['avoid'],
          notice()['points'],
        );
      }
      expect(Notice({...notice(), 'points': []}).canDetour, isFalse);
    },
  );

  testWidgets('traffic checks remain available before the forecast window', (
    tester,
  ) async {
    final details = EventDetails.empty();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeatherForecastCard(
            eventDetails: details.copyWith(
              event: details.event.copyWith(
                startDate: DateTime.now().add(const Duration(days: 24)),
              ),
              currentJourney: MinimalJourney.fromJson({
                'id': 3,
                'file': 'https://example.invalid/track',
              }),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Vérifier le parcours'), findsOneWidget);
  });

  test('an incident off the road uses its projected passage, with a single approximate query on request', () async {
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final report = analyzeRoad((
      journey()..['start'] = ts,
      feed([
        {
          ...notice(point: [6.101, 45.35325]),
          'start': ts - 10,
          'end': null,
        },
      ])..['published'] = ts,
      ts,
    ));
    final focus = roadPassage(report, report.alerts.single);
    expect(focus.point[0], closeTo(6.1, 1e-8));
    expect(focus.point[1], closeTo(45.35325, 1e-8));
    expect(focus.hours, isNull);
    var requests = 0;
    final plan = await focus.forecast(
      RouteWeather(
        MockClient((request) async {
          requests++;
          expect(request.url.host, 'api.open-meteo.com');
          expect(request.url.queryParameters['latitude'], '45.350');
          expect(request.url.queryParameters['longitude'], '6.100');
          expect(request.url.toString(), isNot(contains('45.35325')));
          return http.Response('', 503);
        }),
      ),
    );
    expect(requests, 1);
    expect(plan['start'], report.alerts.single.passage);
    expect(plan['stops'].single['point'], focus.point);
    expect(plan['stops'].single['hours'], isEmpty);
    expect(plan['lines'].single, line);
  });

  testWidgets(
    'a marker, its forecast and the radar keep the same passage until changed',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 870);
      addTearDown(tester.view.reset);
      final report = fixture();
      final warning = report.alerts.last;
      final focus = roadPassage(report, warning);
      final label = 'Voir au ${passageKm(focus.meters)}';
      final key = GlobalKey();
      final refresh = Completer<RoadReport>();
      var first = true;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: HollyTheme.dark,
            home: RoadCheckPage(
              load: () async {
                if (!first) return refresh.future;
                first = false;
                return report;
              },
              detour: (_, _) => throw UnimplementedError(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Voir au km 5,6').first, findsOneWidget);
      await tester.tap(find.bySemanticsLabel('${warning.title} · $label'));
      await tester.pumpAndSettle();
      expect(find.text('Open-Meteo · Prévision déjà chargée'), findsOneWidget);
      await capture(tester, key, 'check-passage');
      await tester.tap(find.text('Prévision au passage'));
      await tester.pumpAndSettle();
      final forecast = tester.widget<RouteWeatherScreen>(
        find.byType(RouteWeatherScreen),
      );
      expect(forecast.focus?.point, focus.point);
      expect(forecast.focus?.passage, warning.passage);
      expect(
        find.textContaining('Prévu à ${passageTime(warning.passage)}'),
        findsOneWidget,
      );
      expect(find.text('Rafales 78 km/h'), findsOneWidget);
      await tester.tap(find.byTooltip('Radar des précipitations'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<RadarScreen>(find.byType(RadarScreen)).focus,
        focus.point,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Actualiser'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Vérification du tracé…'), findsNothing);
      expect(find.text(label).first, findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      refresh.complete(fixture());
      await tester.pumpAndSettle();
      expect(find.text(label).first, findsOneWidget);
      await tester.tap(find.byTooltip('Radar des précipitations'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<RadarScreen>(find.byType(RadarScreen)).focus,
        focus.point,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  for (final mode in ['dark', 'light', 'compact']) {
    testWidgets('road check, alternative and retry in $mode', (tester) async {
      final narrow = mode == 'compact';
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(narrow ? 320 : 390, 860);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      var calls = 0;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: mode == 'light' ? HollyTheme.light : HollyTheme.dark,
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(ctx).copyWith(
                textScaler: TextScaler.linear(narrow ? 1.7 : 1),
                disableAnimations: narrow,
              ),
              child: child!,
            ),
            home: RoadCheckPage(
              load: () async => ++calls == 1
                  ? fixture()
                  : analyzeRoad((journey(), null, now)),
              detour: (report, alert) async {
                final rerouted = variant(report);
                final delta =
                    rerouted.stages.single.meters.last -
                    report.stages.single.meters.last;
                return Detour(rerouted, 420, delta, line, now);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fermeture hivernale'), findsOneWidget);
      expect(find.byTooltip('Radar des précipitations'), findsOneWidget);
      await capture(tester, key, 'check-$mode');
      final button = find.text('Chercher une variante');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Variante proposée'), findsOneWidget);
      await capture(tester, key, 'variant-$mode');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Actualiser'));
      await tester.pumpAndSettle();
      expect(find.text('Vérification incomplète'), findsOneWidget);
      expect(find.text('Aucune alerte détectée'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
