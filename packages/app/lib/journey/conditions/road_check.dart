import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/weather/services/route_weather.dart';

typedef Data = Map<String, dynamic>;

class Notice {
  final String kind, place, details;
  final int start, updated;
  final int? end;
  final List<Location> points;

  Notice(Data row)
    : kind = row['kind'],
      place = row['place'],
      details = row['details'],
      start = row['start'],
      end = row['end'],
      updated = row['updated'],
      points = [for (final p in row['points']) Location.read(p)];

  bool active(int time) => time >= start && (end == null || time <= end!);
  bool get blocking => const {'winter', 'closed', 'blocked'}.contains(kind);
  bool get canDetour =>
      points.isNotEmpty &&
      points.length <= 8 &&
      (blocking ||
          const {
            'works',
            'obstacle',
            'accident',
            'animals',
            'oil',
            'gravel',
            'congestion',
            'slow',
          }.contains(kind));

  String get label => switch (kind) {
    'winter' => 'Fermeture hivernale',
    'closed' => 'Route barrée',
    'blocked' => 'Route impraticable',
    'works' => 'Travaux',
    'lanes' => 'Circulation réduite',
    'congestion' => 'Bouchon signalé',
    'slow' => 'Trafic ralenti',
    'gravel' => 'Gravillons',
    'oil' => 'Hydrocarbures sur la chaussée',
    'animals' => 'Animaux sur la chaussée',
    'ice' => 'Verglas signalé',
    'snow' => 'Neige sur la chaussée',
    'surface' => 'Chaussée dégradée ou glissante',
    'accident' => 'Accident signalé',
    _ => 'Obstacle signalé',
  };
}

class RoadAlert {
  final int stage, passage, date;
  final double at;
  final String title, place, details;
  final Notice? notice;
  const RoadAlert(
    this.stage,
    this.at,
    this.passage,
    this.title,
    this.place,
    this.details,
    this.date, [
    this.notice,
  ]);

  bool get weather => notice == null;
  bool get blocking => notice?.blocking == true;
}

class RoadStage {
  final Data track;
  final List<Data> stops;
  final int start;
  final List<Location> path;
  final List<double> meters;
  double get offset => (stops.first['meters'] as num).toDouble();

  RoadStage(this.track, this.stops, this.start)
    : path = [for (final p in track['points']) Location.read(p)],
      meters = [for (final p in track['points']) (p[2] as num).toDouble()];

  // Arrival and departure are different times at a roadbook stop.
  int passage(double at) {
    for (var i = 1; i < stops.length; i++) {
      final a = stops[i - 1], b = stops[i];
      final left = a['at'] as num, right = b['at'] as num;
      final arrival = a['seconds'] as int;
      if (at <= left) return start + arrival;
      if (at > right) continue;
      final departure = arrival + (a['pause'] as int? ?? 0) * 60;
      final t = (at - left) / (right - left);
      return start +
          departure +
          (t * ((b['seconds'] as int) - departure)).round();
    }
    return start + (stops.last['seconds'] as int);
  }

  // DATEX may specify only one point or the two ends of a road section.
  // Never invent a straight road between them, or across two GPX stages.
  // Merge nearby projections but keep the return pass of a loop.
  Iterable<double> passes(Location p, {double radius = 150}) sync* {
    final east = p.eastScale;
    final lat = radius / 111195, lon = radius / east;
    double? best;
    double last = 0, nearest = double.infinity;
    for (var i = 1; i < path.length; i++) {
      final a = path[i - 1], b = path[i];
      if (p.y < math.min(a.y, b.y) - lat ||
          p.y > math.max(a.y, b.y) + lat ||
          p.x < math.min(a.x, b.x) - lon ||
          p.x > math.max(a.x, b.x) + lon) {
        continue;
      }
      final x = (p.x - a.x) * east, y = (p.y - a.y) * 111195;
      final dx = (b.x - a.x) * east, dy = (b.y - a.y) * 111195;
      final norm = dx * dx + dy * dy;
      if (norm == 0) continue;
      final t = ((x * dx + y * dy) / norm).clamp(0.0, 1.0);
      final u = x - t * dx, v = y - t * dy;
      final gap = u * u + v * v;
      if (gap > radius * radius) continue;
      final at = meters[i - 1] + t * (meters[i] - meters[i - 1]);
      if (best != null && at - last > 500) {
        yield best;
        nearest = double.infinity;
      }
      last = at;
      if (gap < nearest) {
        best = at;
        nearest = gap;
      }
    }
    if (best != null) yield best;
  }
}

class RoadReport {
  final Data plan;
  final List<RoadStage> stages;
  final List<RoadAlert> alerts;
  final int? published;
  final int forecasts;
  int get samples => (plan['stops'] as List).length;
  bool get partial => forecasts != samples || published == null;
  RoadReport(
    this.plan,
    this.stages,
    this.alerts,
    this.published,
    this.forecasts,
  );
}

bool fresh(int published, int now) =>
    published <= now + 300 && published >= now - 3600;

Future<RoadReport> inspectRoad(
  Data plan,
  RouteWeather? weather,
  Future<Data?> Function() bulletin, {
  int? now,
  bool moving = false,
}) async {
  Future<Data?> traffic() async {
    try {
      return await bulletin();
    } catch (_) {
      return null;
    }
  }

  final data = traffic();
  try {
    await weather?.forecast(plan);
  } catch (_) {
    // A distant departure, missing hour or outage must not hide road works.
  }
  return compute(_analyzeRoad, (
    plan,
    await data,
    now ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
    moving,
  ));
}

RoadReport analyzeRoad((Data, Data?, int) input) =>
    _analyzeRoad((input.$1, input.$2, input.$3, false));

RoadReport _analyzeRoad((Data, Data?, int, bool) input) {
  final (plan, feed, now, moving) = input;
  final stages = <RoadStage>[];
  final alerts = <RoadAlert>[];
  final stops = (plan['stops'] as List).cast<Data>();
  var notices = <Notice>[];
  int? published;
  try {
    if (feed != null && fresh(feed['published'], now)) {
      notices = [for (final row in feed['notices']) Notice(row)];
      if (notices.isNotEmpty) published = feed['published'];
    }
  } catch (_) {
    notices = [];
  }
  var forecasts = 0;
  for (final (index, track) in (plan['tracks'] as List).indexed) {
    final stage = RoadStage(
      track,
      stops.where((s) => s['stage'] == index).toList(),
      plan['start'],
    );
    stages.add(stage);
    for (final notice in notices) {
      final matches = [
        for (final point in notice.points)
          for (final at in stage.passes(point))
            if (moving || notice.active(stage.passage(at))) at,
      ];
      if (matches.isEmpty) continue;
      // Guidance must recheck each pass against the rider's changing ETA.
      for (final at in moving ? matches : [matches.reduce(math.min)]) {
        alerts.add(
          RoadAlert(
            index,
            at,
            stage.passage(at),
            notice.label,
            notice.place,
            notice.details,
            notice.updated,
            notice,
          ),
        );
      }
    }
    RoadAlert? previous;
    for (final stop in stage.stops) {
      final time = stage.start + (stop['seconds'] as int);
      final forecast = roadForecast(stop, time);
      if (forecast?.complete == true) forecasts++;
      final alert = forecast?.alert;
      // A stronger gust later on the same road is a separate forecast.
      if (alert != null &&
          (previous == null ||
              previous.title != alert.title ||
              previous.details != alert.details ||
              previous.date != alert.date)) {
        alerts.add(alert);
      }
      previous = alert;
    }
  }
  alerts.sort(
    (a, b) => moving ? a.at.compareTo(b.at) : a.passage.compareTo(b.passage),
  );
  return RoadReport(plan, stages, alerts, published, forecasts);
}

class RoadForecast {
  final double? temperature, gust, rain;
  final int? code;
  final RoadAlert? alert;

  const RoadForecast(
    this.temperature,
    this.gust,
    this.rain,
    this.code,
    this.alert,
  );

  bool get complete =>
      temperature != null && gust != null && rain != null && code != null;
}

// Open-Meteo's gust and precipitation values cover the preceding hour.
// Match UTC timestamps, never a local array index across a change of time.
RoadForecast? roadForecast(Data stop, int time) {
  final hours = stop['hours'];
  if (hours is! Map || hours['time'] is! List) return null;
  final hour = ((time + 3599) ~/ 3600) * 3600;
  final i = (hours['time'] as List).indexOf(hour);
  if (i < 0) return null;
  double? value(String name) {
    final values = hours[name];
    final v = values is List ? values.elementAtOrNull(i) : null;
    return v is num && v.isFinite ? v.toDouble() : null;
  }

  final temp = value('temperature_2m'), gust = value('wind_gusts_10m');
  final rain = value('precipitation'), code = value('weather_code')?.toInt();
  if (temp == null && gust == null && rain == null && code == null) return null;
  final risks = [
    if (const {56, 57, 66, 67}.contains(code))
      'Pluie verglaçante'
    else if (temp != null && temp <= 2 || code == 48)
      'Risque de gel',
    if (gust != null && gust >= 60) 'Fortes rafales',
    if (const {95, 96, 99}.contains(code))
      'Orage'
    else if (const {71, 73, 75, 77, 85, 86}.contains(code))
      'Neige'
    else if (const {65, 82}.contains(code) || rain != null && rain >= 5)
      'Forte pluie'
    else if (code == 45 || code == 48)
      'Brouillard',
  ];
  if (risks.isEmpty) return RoadForecast(temp, gust, rain, code, null);
  final detail = [
    if (temp != null) '${temp.toStringAsFixed(1).replaceFirst('.', ',')} °C',
    if (gust != null) 'Rafales à ${gust.round()} km/h',
    if (rain != null && rain > 0)
      '${rain.toStringAsFixed(1).replaceFirst('.', ',')} mm en 1 h',
  ].join(' · ');
  return RoadForecast(
    temp,
    gust,
    rain,
    code,
    RoadAlert(
      stop['stage'],
      (stop['at'] as num).toDouble(),
      time,
      risks.join(' · '),
      stop['name'] ?? '',
      detail,
      hour,
    ),
  );
}
