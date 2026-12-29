import 'dart:math' as math;

import 'package:hollybike/journey/conditions/road_check.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:http/http.dart' as http;

import 'guide_route.dart';
import 'guide_session.dart';

/// Seconds between two arrivals on the active leg. A pause belongs to the
/// departing leg. Untimed GPX sections use the speed of the selected activity.
int guideSeconds(GuideRoute route, double from, double to) {
  from = from.clamp(0, route.length);
  to = to.clamp(0, route.length);
  if (to <= from) return 0;
  double elapsed = 0, left = 0;
  int? departure = 0;
  for (final stop in route.checkpoints) {
    final right = stop.at;
    final start = math.max(from, left), end = math.min(to, right);
    final arrival = stop.seconds;
    if (end > start) {
      final secondsPerMeter =
          arrival != null && departure != null && arrival > departure
          ? (arrival - departure) / (right - left)
          : 3.6 / route.kph;
      elapsed += (end - start) * secondsPerMeter;
    }
    if (right >= to) return elapsed.round();
    if (right >= from) elapsed += stop.pause * 60;
    departure = arrival == null ? null : arrival + stop.pause * 60;
    left = right;
  }
  return (elapsed + (to - math.max(from, left)) * 3.6 / route.kph).round();
}

extension type GuideWeather(RoadForecast _sample) implements RoadForecast {
  String get summary {
    final label = switch (code) {
      0 || 1 => 'Dégagé',
      2 => 'Éclaircies',
      3 => 'Couvert',
      45 || 48 => 'Brouillard',
      51 || 53 || 55 => 'Bruine',
      56 || 57 || 66 || 67 => 'Verglaçant',
      61 || 63 || 65 => 'Pluie',
      71 || 73 || 75 || 77 || 85 || 86 => 'Neige',
      80 || 81 || 82 => 'Averses',
      95 || 96 || 99 => 'Orage',
      _ => null,
    };
    return [
      if (temperature != null) '${temperature!.round()} °C',
      ?label,
      if (temperature == null && label == null)
        if (gust != null)
          'Rafales ${gust!.round()} km/h'
        else if (rain != null)
          '${rain!.toStringAsFixed(1).replaceFirst('.', ',')} mm'
        else
          'Prévision partielle',
    ].join(' · ');
  }
}

class GuideHazard {
  final String id, title, place, details;
  final Location point;
  final double distance;
  final int passage;
  final String? _kind;
  final bool blocking;

  GuideHazard._(
    this.id,
    RoadAlert alert,
    this.point,
    this.distance,
    this.passage,
  ) : title = alert.title,
      place = alert.place,
      details = alert.details,
      blocking = alert.blocking,
      _kind = alert.notice?.kind;

  bool get weather => _kind == null;
  String get shortTitle => switch (_kind) {
    'animals' => 'Animaux',
    'oil' => 'Hydrocarbures',
    'surface' => 'Chaussée à risque',
    'snow' => 'Chaussée enneigée',
    null => title.split(' · ').first,
    _ => title,
  };
  bool get serious =>
      blocking ||
      weather ||
      const {
        'ice',
        'snow',
        'surface',
        'gravel',
        'oil',
        'animals',
        'accident',
        'obstacle',
      }.contains(_kind);
}

abstract interface class GuideConditionsSource {
  Future<GuideConditions> load(
    GuideSession session,
    int now, {
    required bool weather,
  });
  void close();
}

const _horizon = 30000.0;
const _spacing = 5000.0;

/// One bounded snapshot, tied to the exact route or temporary return leg.
/// Public timestamps use the same epoch milliseconds as GuideSession.
class _Snapshot {
  final GuideRoute _route;
  final double _from;
  final int loadedAt;
  final bool weatherEnabled, weatherAvailable, partial;
  final int? _published;
  final List<Data> _stops;
  final List<RoadAlert> _traffic;

  _Snapshot(
    this._route,
    this._from,
    this.loadedAt,
    this.weatherEnabled,
    RoadReport? report,
  ) : _published = report?.published,
      _stops = report?.stages.first.stops ?? const [],
      _traffic = report?.alerts.where((a) => !a.weather).toList() ?? const [],
      weatherAvailable =
          weatherEnabled &&
          report != null &&
          report.stages.first.stops.any(
            (s) =>
                roadForecast(
                  s,
                  report.stages.first.start + (s['seconds'] as int),
                ) !=
                null,
          ),
      partial =
          report?.published == null ||
          weatherEnabled && report!.forecasts < report.samples;

  bool _recent(int now) => now >= loadedAt && now - loadedAt < 600000;

  bool trafficAt(int now) =>
      _recent(now) && _published != null && fresh(_published, now ~/ 1000);

  bool isCurrent(GuideSession session, int now) =>
      identical(_route, session.current) &&
      _recent(now) &&
      session.at >= _from - 150 &&
      session.at <= _from + _horizon;
}

/// A lost connection to one provider must not clear a still valid warning
/// from that provider. Keep the original time, route and coverage of each
/// source. A valid bulletin with no local hazards replaces the previous one.
class GuideConditions {
  final _Snapshot _latest, _road, _forecast;

  GuideConditions._(this._latest, {_Snapshot? road, _Snapshot? forecast})
    : _road = road ?? _latest,
      _forecast = forecast ?? _latest;

  GuideConditions retaining(
    GuideConditions? previous,
    GuideSession session,
    int now,
  ) {
    if (previous == null || !isCurrent(session, now)) return this;
    final keepRoad = !trafficAvailable && previous.trafficAt(now, session);
    final keepForecast =
        weatherEnabled &&
        !weatherAvailable &&
        previous.weatherAvailable &&
        previous._forecast.isCurrent(session, now);
    if (!keepRoad && !keepForecast) return this;
    return GuideConditions._(
      _latest,
      road: keepRoad ? previous._road : null,
      forecast: keepForecast ? previous._forecast : null,
    );
  }

  int get loadedAt => _latest.loadedAt;
  int get trafficLoadedAt => _road.loadedAt;
  bool get partial => _latest.partial;
  bool get trafficAvailable => _road._published != null;
  bool get weatherEnabled => _latest.weatherEnabled;
  bool get weatherAvailable => _forecast.weatherAvailable;

  bool trafficAt(int now, [GuideSession? session]) =>
      _road.trafficAt(now) &&
      (session == null || _road.isCurrent(session, now));

  bool isCurrent(GuideSession session, int now) =>
      _latest.isCurrent(session, now);

  static bool needsNewSection(double from, double at) =>
      at < from - 150 || at >= from + _spacing;

  bool refreshDue(GuideSession session, int now) =>
      !isCurrent(session, now) ||
      now - loadedAt >= (partial ? 60000 : 300000) ||
      needsNewSection(_latest._from, session.at) ||
      trafficAvailable && !trafficAt(now, session);

  bool _onRoute(GuideSession session, int now) =>
      isCurrent(session, now) &&
      !session.off &&
      !session.checkingDirection &&
      !session.wrongWay &&
      !session.arrived &&
      (session.fix == null || session.fresh(now));

  GuideWeather? weatherAt(GuideSession session, int now) {
    if (!weatherAvailable ||
        !_forecast.isCurrent(session, now) ||
        !_onRoute(session, now)) {
      return null;
    }
    final nearest = _forecast._stops.reduce(
      (a, b) =>
          ((a['at'] as double) - session.at).abs() <=
              ((b['at'] as double) - session.at).abs()
          ? a
          : b,
    );
    final sample = roadForecast(nearest, now ~/ 1000);
    return sample == null ? null : GuideWeather(sample);
  }

  List<GuideHazard> ahead(
    GuideSession session,
    int now, {
    bool includeWeather = true,
  }) {
    if (!_onRoute(session, now)) return const [];
    final route = session.current;
    final from = session.at;
    final alerts = <GuideHazard>[];
    final seen = <String>{};
    int passage(double at) => now + guideSeconds(route, from, at) * 1000;
    void add(String id, RoadAlert alert, double at, int time) {
      if (seen.add(id)) {
        alerts.add(GuideHazard._(id, alert, route.point(at), at - from, time));
      }
    }

    if (trafficAt(now, session)) {
      for (final alert in _road._traffic) {
        if (alert.at < from || alert.at > _road._from + _horizon) continue;
        final notice = alert.notice!;
        final time = passage(alert.at);
        if (!notice.active(time ~/ 1000)) continue;
        final p = notice.points.first;
        add(
          '${notice.kind}:${notice.start}:${p.x}:${p.y}',
          alert,
          alert.at,
          time,
        );
      }
    }

    if (includeWeather &&
        weatherAvailable &&
        _forecast.isCurrent(session, now)) {
      void weather(RoadAlert? alert, double at, int time) {
        if (alert != null) {
          add('weather:${alert.date}:${alert.title}', alert, at, time);
        }
      }

      weather(weatherAt(session, now)?.alert, from, now);
      for (final stop in _forecast._stops) {
        final at = stop['at'] as double;
        if (at <= from) continue;
        final time = passage(at);
        weather(roadForecast(stop, time ~/ 1000)?.alert, at, time);
      }
    }
    alerts.sort((a, b) => a.distance.compareTo(b.distance));
    return alerts;
  }
}

class GuideConditionsService implements GuideConditionsSource {
  final RoadbookService _service;
  final http.Client _client;
  bool _closed = false;

  /// Both clients are dedicated to guidance, so closing cancels pending loads.
  GuideConditionsService(this._service, {http.Client? client})
    : _client = client ?? http.Client();

  @override
  Future<GuideConditions> load(
    GuideSession session,
    int now, {
    required bool weather,
  }) async {
    final route = session.current, from = session.at;
    RoadReport? report;
    if (!_closed) {
      try {
        report = await inspectRoad(
          _plan(route, from, now ~/ 1000),
          weather ? RouteWeather(_client) : null,
          _service.conditions,
          now: now ~/ 1000,
          moving: true,
        );
      } catch (_) {
        // A cancelled or malformed bulletin must not interrupt navigation.
      }
    }
    return GuideConditions._(
      _Snapshot(route, from, now, weather, _closed ? null : report),
    );
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _service.close();
    _client.close();
  }
}

Data _plan(GuideRoute route, double from, int start) {
  final to = math.min(route.length, from + _horizon);
  // Keep a margin beyond the projection radius. Otherwise an incident just
  // behind the rider could snap to the beginning of the clipped line.
  final left = math.max(0.0, from - 200),
      right = math.min(route.length, to + 200);
  final first = route.segment(left), last = route.segment(right);
  final points = [
    [...route.point(left).coordinates, left],
    if (last - first > 1500)
      for (var at = left + 20; at < right; at += 20)
        [...route.point(at).coordinates, at]
    else
      for (var i = first + 1; i <= last; i++)
        if (route.distances[i] < right)
          [...route.path[i].coordinates, route.distances[i]],
    [...route.point(right).coordinates, right],
  ];

  Data sample(double at) => {
    'stage': 0, 'at': at, 'meters': at,
    'seconds': guideSeconds(route, from, at),
    // Only approximate route points reach Open-Meteo. Never read a GPS fix.
    'point': [
      for (final v in route.point(at).coordinates) (v * 100).round() / 100,
    ],
  };
  return {
    'tracks': <Data>[
      {'points': points},
    ],
    'start': start,
    'duration': guideSeconds(route, from, to),
    'stops': <Data>[
      for (var at = from; at < to; at += _spacing) sample(at),
      sample(to),
    ],
  };
}
