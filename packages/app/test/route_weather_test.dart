import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/trip/trip.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final date = DateTime.now().toUtc().add(const Duration(days: 1));
MinimalJourney journey(int id) => MinimalJourney.fromJson({
  'id': id,
  'file': 'https://example.invalid/path/$id?signature=test',
});
EventDetails event({int? minutes, int count = 1}) {
  final base = EventDetails.empty();
  return base.copyWith(
    event: base.event.copyWith(
      startDate: date,
      endDate: minutes == null ? null : date.add(Duration(minutes: minutes)),
    ),
    journeySteps: [
      for (int i = count; i >= 1; i--)
        EventJourneyStep(
          name: null,
          id: i,
          journeyId: i,
          position: i,
          isCurrent: i == 1,
          journey: journey(i),
        ),
    ],
  );
}

const line = {
  'points': [
    [5.9, 45.6, 0.0],
    [5.9, 45.7, 10000.0],
    [5.9, 45.8, 20000.0],
  ],
};

void main() {
  test('a two-day overview uses each day’s start and never includes the night as riding time', () {
    final start = DateTime(2026, 6, 6, 9);
    final finish = DateTime(2026, 6, 7, 17);
    final base = event(count: 2);
    final details = base.copyWith(
      event: base.event.copyWith(startDate: start, endDate: finish),
    );
    final trip = TripPlan(
      revision: 1,
      self: 1,
      manager: false,
      members: const {},
      days: [
        for (final n in [2, 1])
          TripDay(
            date: '2026-06-0${5 + n}',
            title: 'J$n',
            start: DateTime(2026, 6, 5 + n, 9),
            finish: DateTime(2026, 6, 5 + n, 17),
            steps: [n],
          ),
      ],
    );
    final days = RouteWeather.days(details, trip);
    expect(days.map((day) => day.details.event.name), ['J1', 'J2']);
    expect(days.last.details.journeySteps.single.id, 2);
    expect(days.last.estimated, isFalse);
    final plan = RouteWeather.timetable(days.last.details, [line]);
    expect(
      plan['start'] + plan['stops'][0]['seconds'],
      DateTime(2026, 6, 7, 9).millisecondsSinceEpoch ~/ 1000,
    );
    final fallback = RouteWeather.days(details, null).single;
    expect(fallback.estimated, isTrue);
    expect(fallback.details.event.endDate, isNull);
    expect(fallback.details.journeySteps, hasLength(2));
  });

  test('roadbook pauses survive rescheduling, including later stages', () {
    final geo = {
      'type': 'Feature',
      'properties': {
        'roadbook': {
          'version': 1,
          'doc': {
            'start': 0,
            'stops': [
              for (final name in ['Chambéry', 'Granier', 'Grenoble'])
                {
                  'kind': 'pause',
                  'name': name,
                  'pause': name == 'Granier' ? 20 : 0,
                },
            ],
          },
          'sections': [
            {'end': 1, 'seconds': 600},
            {'end': 2, 'seconds': 900},
          ],
        },
      },
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          [5.9, 45.6],
          [5.9, 45.7],
          [5.9, 45.8],
        ],
      },
    };
    final track =
        jsonDecode(prepareReplay(jsonEncode(geo))) as Map<String, dynamic>;
    final d = event(minutes: 120, count: 2);
    final plan = RouteWeather.timetable(d, [track, track]);
    final later = RouteWeather.timetable(
      d.copyWith(
        event: d.event.copyWith(
          startDate: date.add(const Duration(minutes: 30)),
        ),
      ),
      [track, track],
    );
    expect(later['start'] - plan['start'], 1800);
    expect(later['duration'], 5400);
    expect(later['stops'], plan['stops']);
    final passes = (plan['stops'] as List).where((s) => s['name'] == 'Granier');
    expect(passes.map((s) => s['seconds']), [600, 3300]);
    expect(passes.first['pause'], 20);
    final changed = d.copyWith(
      journeySteps: d.journeySteps
          .map(
            (step) => EventJourneyStep.fromJson({
              ...step.toJson(),
              'pauses': [0, 10, 0],
            }),
          )
          .toList(),
    );
    expect(RouteWeather.timetable(changed, [track, track])['duration'], 4200);
    expect(track['schedule'][1]['pause'], 20);
    final invalid = {
      ...geo,
      'properties': {
        'roadbook': {
          'version': 1,
          'doc': {'stops': 'bad'},
        },
      },
    };
    expect(jsonDecode(prepareReplay(jsonEncode(invalid)))['schedule'], isNull);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  test('uses the scheduled window and orders disconnected GPX stages without bridging the gap', () {
    final details = event(minutes: 120, count: 2);
    expect(RouteWeather.stages(details).map((j) => j.id), [1, 2]);
    final result = RouteWeather.timetable(details, [
      line,
      {
        'points': [
          [6, 46, 0.0],
          [6, 46.1, 10000.0],
        ],
      },
    ]);
    expect(result['lines'], hasLength(2));
    expect(result['distance'], 30000);
    final stops = result['stops'] as List;
    expect(stops.map((s) => s['seconds']), [0, 2400, 4800, 4800, 7200]);
    expect(stops[2]['point'], [5.9, 45.8]);
    expect(stops[3]['point'], [6, 46]);
    expect(stops.last['name'], 'Arrivée');
  });

  test('scales a timed GPX to the planned duration and rejects implausible timestamps', () {
    final timed = {
      ...line,
      'times': [0, 1200000, 1800000],
    };
    final result = RouteWeather.timetable(event(minutes: 60), [timed]);
    expect(result['timed'], isTrue);
    expect(result['stops'][1]['seconds'], 1600);
    expect(RouteWeather.timetable(event(), [timed])['duration'], 1800);
    final fallback = RouteWeather.timetable(event(minutes: 1), [
      {
        ...line,
        'times': [0, 5, 10],
      },
    ]);
    expect(fallback['timed'], isFalse);
    expect(fallback['duration'], 1440);
  });

  test(
    'uses one public UTC batch per route, without a signed link or user data',
    () async {
      int calls = 0;
      final api = RouteWeather(
        MockClient((request) async {
          calls++;
          if (request.url.host == 'example.invalid') {
            return http.Response(
              '{"type":"LineString","coordinates":[[5.91234,45.6],[5.9,45.8]]}',
              200,
            );
          }
          expect(request.url.host, 'api.open-meteo.com');
          expect(request.headers.containsKey('authorization'), isFalse);
          expect(request.url.toString(), isNot(contains('signature')));
          final query = request.url.queryParameters;
          expect(query['timeformat'], 'unixtime');
          expect(query['timezone'], 'UTC');
          expect(query['longitude']!.split(',').first, '5.912');
          expect(query['latitude']!.split(','), hasLength(4));
          return http.Response(
            jsonEncode([
              for (int i = 0; i < 4; i++)
                {
                  'hourly': {
                    'temperature_2m': [i],
                  },
                },
            ]),
            200,
          );
        }),
      );
      final plan = await api.load(event(minutes: 60));
      expect(calls, 2);
      expect(plan['stops'][2]['hours']['temperature_2m'], [2]);
      expect(jsonEncode(plan), isNot(contains('signature')));
    },
  );

  test('an incomplete batch cannot relabel a different station', () async {
    final api = RouteWeather(
      MockClient(
        (r) async => http.Response(
          r.url.host == 'example.invalid'
              ? '{"type":"LineString","coordinates":[[5.91,45.6],[5.9,45.8]]}'
              : '[]',
          200,
        ),
      ),
    );
    await expectLater(api.load(event()), throwsFormatException);
  });

  test('missing place names are optional and only unnamed coordinates are requested', () async {
    final requests = <Uri>[];
    final api = RouteWeather(
      MockClient((r) async {
        requests.add(r.url);
        return http.Response('[{"nom":"Chindrieux"}]', 200);
      }),
    );
    final plan = RouteWeather.timetable(event(), [line]);
    final names = await api.places(plan).toList();
    expect(names, [(1, 'Chindrieux'), (2, 'Chindrieux')]);
    expect(requests, hasLength(2));
    expect(requests.first.host, 'geo.api.gouv.fr');
    expect(
      requests.first.queryParameters.keys,
      unorderedEquals(['lat', 'lon', 'fields']),
    );
  });

  testWidgets(
    'a track alone enables the weather action, including at large font sizes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.7)),
              child: WeatherForecastCard(eventDetails: event()),
            ),
          ),
        ),
      );
      expect(find.text('Météo sur l’itinéraire'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(RouteWeather.available(EventDetails.empty()), isFalse);
      expect(
        RouteWeather.available(
          EventDetails.empty().copyWith(currentJourney: journey(2)),
        ),
        isTrue,
      );
    },
  );
}
