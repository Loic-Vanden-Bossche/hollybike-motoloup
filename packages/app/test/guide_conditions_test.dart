import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/conditions/road_check.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final hour = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 3600000 * 3600;
final now = (hour + 1800) * 1000;

Location point(num meters) => Location(6.123456, 45.123456 + meters / 111195);

GuideRoute route({List<Data>? stops, bool loop = false}) => GuideRoute.read({
  'points': [
    [...point(0).coordinates, 0],
    if (loop) ...[
      [...point(10000).coordinates, 10000],
      [...point(0).coordinates, 20000],
    ] else
      [...point(50000).coordinates, 50000],
  ],
  'schedule': stops,
});

Data notice(String kind, num at, {int? start, int? end}) => {
  'kind': kind,
  'points': [point(at).coordinates],
  'start': start ?? hour,
  'end': end,
  'updated': hour,
  'place': 'D 123',
  'details': 'Information de circulation',
};

class TestBulletin implements RoadbookService {
  TestBulletin(this.notices, {this.age = 15});
  final List<Data>? notices;
  final int age;
  bool closed = false;
  int requests = 0;

  @override
  Future<Data?> conditions() async {
    requests++;
    if (notices == null) throw StateError('offline');
    return {'published': now ~/ 1000 - age, 'notices': notices};
  }

  @override
  void close() => closed = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

http.Response weatherResponse(http.Request request, {bool partial = false}) {
  final count = request.url.queryParameters['latitude']!.split(',').length;
  return http.Response(
    jsonEncode([
      for (var i = 0; i < count; i++)
        {
          'hourly': {
            'time': [hour + 3600, hour + 7200],
            'temperature_2m': [13.7, 9.0],
            'weather_code': [2, 95],
            if (!partial) 'precipitation': [0.2, 6],
            'wind_gusts_10m': [i == 1 ? 70 : 21, 40],
          },
        },
    ]),
    200,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('interpolates timed legs and counts remaining pauses once', () {
    final path = route(
      stops: [
        {'meters': 0, 'arrival': 0},
        {'meters': 5000, 'arrival': 300, 'pause': 15},
        {'meters': 10000, 'arrival': 1800},
      ],
    );
    expect(guideSeconds(path, 0, 5000), 300);
    expect(guideSeconds(path, 2500, 7500), 150 + 900 + 300);
    expect(guideSeconds(path, 5000, 10000), 1500);
    expect(guideSeconds(path, 7500, 11000), 300 + 72);
    expect(guideSeconds(path, 5100, 5100), 0);
    expect(guideSeconds(route(), 500, 10500), 720);
  });

  test(
    'traffic alone sends no coordinates and filters by distance and ETA',
    () async {
      final session = GuideSession(route());
      session.accept(GuideFix(point(1000), now, 3, 10, 0), now);
      final bulletin = TestBulletin([
        notice('closed', 900),
        notice('closed', 31050),
        notice('ice', 3000, end: now ~/ 1000 + 100),
        notice('works', 3000, start: now ~/ 1000 + 200),
        notice('gravel', 2000, end: now ~/ 1000 + 110),
        {
          ...notice('lanes', 4500),
          'points': [
            [6.2, 45.16],
          ],
        },
      ]);
      var requests = 0;
      final service = GuideConditionsService(
        bulletin,
        client: MockClient((r) async {
          requests++;
          return http.Response('', 500);
        }),
      );
      addTearDown(service.close);
      final data = await service.load(session, now, weather: false);
      expect(bulletin.requests, 1);
      expect(requests, 0);
      expect(data.partial, isFalse);
      expect(data.weatherEnabled, isFalse);
      expect(data.weatherAt(session, now), isNull);
      final alert = data.ahead(session, now).single;
      expect(alert.title, 'Gravillons');
      expect(alert.distance, closeTo(1000, 0.1));
      expect(alert.passage, now + 72000);
      expect(alert.point.distance(point(2000)), lessThan(.1));
      expect(alert.serious, isTrue);
      expect(alert.blocking, isFalse);

      final later = now + 70000;
      session.accept(GuideFix(point(1000), later, 3, 0, 0), later);
      expect(data.ahead(session, later).single.title, 'Travaux');
      expect(data.ahead(session, later + 11000), isEmpty);
      session.accept(
        GuideFix(point(7000), later + 100000, 3, 10, 0),
        later + 100000,
      );
      expect(data.refreshDue(session, later + 100000), isTrue);
      expect(data.ahead(session, later + 100000), isEmpty);
    },
  );

  test('traffic distinguishes slowdowns and motorcycle hazards', () async {
    final session = GuideSession(route());
    final service = GuideConditionsService(
      TestBulletin([
        notice('congestion', 100),
        notice('slow', 200),
        notice('oil', 300),
        notice('animals', 400),
        notice('blocked', 500),
      ]),
    );
    addTearDown(service.close);
    final data = await service.load(session, now, weather: false);
    final alerts = data.ahead(session, now);
    expect(alerts.map((a) => a.title), [
      'Bouchon signalé',
      'Trafic ralenti',
      'Hydrocarbures sur la chaussée',
      'Animaux sur la chaussée',
      'Route impraticable',
    ]);
    expect(alerts.map((a) => a.serious), [false, false, true, true, true]);
    expect(alerts.last.blocking, isTrue);
  });

  test('preserves active return pass and invalidates a changed route or stale bulletin', () async {
    final session = GuideSession(route(loop: true));
    final service = GuideConditionsService(
      TestBulletin([
        notice('closed', 2000, start: now ~/ 1000 + 900),
      ], age: 3590),
    );
    addTearDown(service.close);
    final data = await service.load(session, now, weather: false);
    expect(data.ahead(session, now).single.distance, closeTo(18000, 0.1));
    expect(data.refreshDue(session, now), isFalse);
    expect(data.trafficAt(now + 11000), isFalse);
    expect(data.refreshDue(session, now + 11000), isTrue);
    expect(data.ahead(session, now + 11000), isEmpty);
    session.connector = route();
    expect(data.isCurrent(session, now), isFalse);
    expect(data.ahead(session, now), isEmpty);
    final link = await service.load(session, now, weather: false);
    expect(link.isCurrent(session, now), isTrue);
    expect(link.ahead(session, now), isEmpty);
    session.connector = null;
    expect(link.isCurrent(session, now), isFalse);
  });

  test('one public request contains only rounded route samples and uses UTC passage hours', () async {
    final session = GuideSession(route());
    const live = Location(6.123556, 45.123456);
    session.accept(GuideFix(live, now, 3, 10, 0), now);
    final requests = <http.Request>[];
    final service = GuideConditionsService(
      TestBulletin([notice('works', 7000)]),
      client: MockClient((r) async {
        requests.add(r);
        return weatherResponse(r);
      }),
    );
    addTearDown(service.close);
    final data = await service.load(session, now, weather: true);
    final request = requests.single;
    expect(request.url.host, 'api.open-meteo.com');
    expect(request.headers.containsKey('authorization'), isFalse);
    expect(
      request.url.queryParameters['longitude']!.split(','),
      List.filled(7, '6.120'),
    );
    expect(request.url.queryParameters['latitude']!.split(',').first, '45.120');
    expect(data.partial, isFalse);
    final weather = data.weatherAt(session, now)!;
    expect(weather.summary, '14 °C · Éclaircies');
    expect(weather.gust, 21);
    expect(weather.rain, .2);
    final hazards = data.ahead(session, now);
    expect(hazards.map((a) => a.title), ['Fortes rafales', 'Travaux', 'Orage']);
    expect(hazards.first.distance, 5000);
    expect(hazards.last.distance, 30000);
    expect(hazards.last.passage, now + 2160000);
    expect(hazards.last.weather, isTrue);
    expect(
      data.ahead(session, now, includeWeather: false).single.title,
      'Travaux',
    );
    expect(data.refreshDue(session, now + 300000), isTrue);
    expect(data.isCurrent(session, now + 600000), isFalse);
    session.off = true;
    expect(data.ahead(session, now), isEmpty);
    expect(data.weatherAt(session, now), isNull);
  });

  test('retains partial forecasts during traffic outages and handles closed clients', () async {
    final session = GuideSession(
      route(
        stops: [
          {'meters': 1000, 'pause': 30},
        ],
      ),
    );
    final bulletin = TestBulletin(null);
    final service = GuideConditionsService(
      bulletin,
      client: MockClient((r) async => weatherResponse(r, partial: true)),
    );
    addTearDown(service.close);
    final data = await service.load(session, now, weather: true);
    expect(data.partial, isTrue);
    expect(data.trafficAvailable, isFalse);
    expect(data.weatherAvailable, isTrue);
    expect(data.weatherAt(session, now)!.rain, isNull);
    expect(data.ahead(session, now).single.title, 'Orage');
    expect(data.ahead(session, now).single.distance, 5000);
    service.close();
    expect(bulletin.closed, isTrue);
    final cancelled = await service.load(session, now, weather: true);
    expect(cancelled.partial, isTrue);
    expect(cancelled.weatherAvailable, isFalse);
    expect(cancelled.ahead(session, now), isEmpty);
    expect(bulletin.requests, 1);
  });

  test('forecast failure preserves traffic, expired data never pretends the road is clear', () async {
    final session = GuideSession(route());
    for (final age in [0, 3601]) {
      final service = GuideConditionsService(
        TestBulletin([notice('ice', 100)], age: age),
        client: MockClient((r) async => http.Response('', 503)),
      );
      addTearDown(service.close);
      final data = await service.load(session, now, weather: true);
      expect(data.partial, isTrue);
      expect(data.weatherAvailable, isFalse);
      expect(data.trafficAvailable, age == 0);
      expect(data.ahead(session, now), hasLength(age == 0 ? 1 : 0));
      expect(data.refreshDue(session, now), isFalse);
    }
  });
}
