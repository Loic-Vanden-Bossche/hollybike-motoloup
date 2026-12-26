import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/journey/conditions/road_check.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_fuel.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'crew_watch_test.dart' as club;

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
            'time': [hour, hour + 3600, hour + 7200],
            'temperature_2m': [14.3, 13.7, 9.0],
            'weather_code': [2, 95, 95],
            if (!partial) 'precipitation': [0, 0.2, 6],
            'wind_gusts_10m': [0, i == 1 ? 70 : 21, 40],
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
    // The storm starts on the hour, exactly 30 min (25 km) into the route.
    expect(hazards.last.distance, 25000);
    expect(hazards.last.passage, now + 1800000);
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

  test(
    'failed refresh keeps each source only within its own original lifetime',
    () async {
      final session = GuideSession(route());
      final first = GuideConditionsService(
        TestBulletin([notice('oil', 1200)], age: 3500),
        client: MockClient((r) async => weatherResponse(r)),
      );
      final outage = GuideConditionsService(
        TestBulletin(null),
        client: MockClient((r) async => http.Response('', 503)),
      );
      addTearDown(first.close);
      addTearDown(outage.close);
      final original = await first.load(session, now, weather: true);
      final later = now + 60000;
      final failed = await outage.load(session, later, weather: true);
      final kept = failed.retaining(original, session, later);
      expect(kept.partial, isTrue);
      expect(kept.trafficLoadedAt, now);
      expect(kept.refreshDue(session, later), isFalse);
      expect(kept.ahead(session, later).first.shortTitle, 'Hydrocarbures');
      final retry = later + 60000;
      expect(kept.refreshDue(session, retry), isTrue);
      expect(kept.trafficAt(retry), isFalse);
      expect(kept.ahead(session, retry).every((a) => a.weather), isTrue);
      final failedAgain = await outage.load(session, retry, weather: true);
      final again = failedAgain.retaining(kept, session, retry);
      expect(
        again.weatherAt(session, retry)?.temperature,
        closeTo(13.98, 1e-6),
      );
      expect(again.weatherAt(session, now + 600000), isNull);
      expect(again.ahead(session, now + 600000), isEmpty);
      session.connector = route();
      final changed = await outage.load(session, later, weather: true);
      final newLeg = changed.retaining(original, session, later);
      expect(newLeg.weatherAvailable, isFalse);
      expect(newLeg.trafficAvailable, isFalse);
    },
  );

  test('a fresh bulletin clears resolved hazards and weather opt-out removes cached forecasts', () async {
    final session = GuideSession(route());
    final bulletin = TestBulletin([notice('gravel', 500)]);
    var outage = false;
    final service = GuideConditionsService(
      bulletin,
      client: MockClient(
        (r) async => outage ? http.Response('', 503) : weatherResponse(r),
      ),
    );
    addTearDown(service.close);
    final original = await service.load(session, now, weather: true);
    expect(original.ahead(session, now).first.shortTitle, 'Gravillons');
    bulletin.notices!.first = notice('works', 40000);
    outage = true;
    final later = now + 60000;
    final update = await service.load(session, later, weather: true);
    final fresh = update.retaining(original, session, later);
    expect(fresh.trafficLoadedAt, later);
    expect(fresh.trafficAt(later), isTrue);
    expect(fresh.weatherAt(session, later)?.temperature, closeTo(13.99, 1e-6));
    expect(fresh.ahead(session, later).where((h) => !h.weather), isEmpty);
    final disabled = await service.load(session, later, weather: false);
    final off = disabled.retaining(fresh, session, later);
    expect(off.weatherAvailable, isFalse);
    expect(off.weatherAt(session, later), isNull);
    expect(off.ahead(session, later), isEmpty);
  });

  test(
    'warns again on a return pass, not on duplicates or the end of one section',
    () async {
      final path = route(loop: true);
      GuideSession riding(double at, int time, double heading) =>
          GuideSession(path)
            ..accept(GuideFix(point(at), time, 3, 15, heading), time);
      final session = riding(8200, now, 0);
      final zone = {
        ...notice('gravel', 9000),
        'points': [point(9000).coordinates, point(9750).coordinates],
      };
      final service = GuideConditionsService(TestBulletin([zone, zone]));
      addTearDown(service.close);
      final data = await service.load(session, now, weather: false);
      final voice = GuideAnnouncements();
      String? announce(GuideSession session, int time) {
        final frame = GuideScene.read(session, time, conditions: data);
        expect(frame.hazards, hasLength(1));
        return voice.next(session, frame, time);
      }

      expect(announce(session, now), contains('Gravillons'));
      expect(announce(riding(8500, now + 20000, 0), now + 20000), isNull);
      expect(announce(riding(9250, now + 70000, 0), now + 70000), isNull);
      final returning = now + 150000;
      expect(
        announce(riding(9500, returning, 180), returning),
        contains('Gravillons'),
      );
    },
  );

  test('an approaching station stays visible despite a distant advisory and reserve reminder', () async {
    final session = GuideSession(
      route(
        stops: [
          {'kind': 'fuel', 'meters': 500, 'name': 'Station du port'},
        ],
      ),
    )..accept(GuideFix(point(0), now, 3, 10, 0), now);
    final fuel = GuideFuel.read(
      {
        'bike': {'tank': 18, 'reserve': 20},
        'reading': {'key': 'step:5', 'time': now, 'limit': 26000},
        'consumption': 5,
      },
      'step:5',
      now,
    );
    final service = GuideConditionsService(
      TestBulletin([notice('works', 1800)]),
    );
    addTearDown(service.close);
    final data = await service.load(session, now, weather: false);
    final frame = GuideScene.read(session, now, conditions: data, fuel: fuel);
    expect(frame.alerts.map((a) => a.title), [
      'Station prévue',
      'Travaux',
      'Réserve en approche',
    ]);
    expect(
      GuideAnnouncements().next(session, frame, now),
      contains('Station prévue'),
    );
    session.connector = route();
    final link = GuideScene.read(session, now, conditions: data, fuel: fuel);
    expect(link.stop, isNull);
    expect(link.range, isNull);
    expect(link.alerts, isEmpty);
  });

  test('a large group keeps help pins, drops withdrawn GPS and clears ended signals', () {
    final crew = club.watch()
      ..connection(true)
      ..update(
        RideGroup.fromJson({
          'self': 1,
          'now': club.time(10),
          'phase': 'Now',
          'start': club.start,
          'members': [
            for (int id = 1; id <= 28; id++)
              {
                'id': id,
                'name': id == 28 ? 'E\u0301milie Martin' : 'Pilote $id',
                'pace': 'main',
                'duty': 'rider',
                'attendance': 'here',
                'organizer': false,
                if (id == 28) ...{
                  'signal': 'mechanical',
                  'reported': club.time(9),
                },
              },
          ],
        }),
      );
    for (var id = 2; id <= 28; id++) {
      crew.receive(club.fix(id, 10, north: id * 20.0));
    }
    final session = GuideSession(
      GuideRoute.read({
        'points': [
          [6, 45, 0],
          [6, 45.2, 22240],
        ],
      }),
    )..accept(GuideFix(const Location(6, 45), now, 3, 14, 0), now);
    GuideScene frame() => GuideScene.read(session, now, crew: crew);
    final busy = frame();
    expect(busy.riders, hasLength(27));
    expect(busy.pins, hasLength(24));
    expect(busy.pins.first.kind, 'help');
    expect(busy.pins.first.mapLabel, 'E\u0301M');
    crew.withdraw(28);
    expect(frame().pins.any((p) => p.kind == 'help'), isFalse);
    expect(frame().alerts.single.title, 'Problème mécanique');
    crew.connection(false);
    expect(frame().pins, isEmpty);
    expect(frame().signals, hasLength(1));
    crew.update(club.group(11, live: false));
    expect(frame().signals, isEmpty);
    expect(frame().alerts, isEmpty);
  });
}
