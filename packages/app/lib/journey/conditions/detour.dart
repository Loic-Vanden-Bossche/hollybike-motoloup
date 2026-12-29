import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/weather/services/route_weather.dart';

import 'road_check.dart';

const _noRoute = FormatException(
  'Aucune variante vérifiable. Consultez les déviations locales avant de partir.',
);

class Detour {
  final RoadReport report;
  final int extraSeconds;
  final double extraMeters;
  final List<Point> original;
  final int calculated;
  Detour(
    this.report,
    this.extraSeconds,
    this.extraMeters,
    this.original,
    this.calculated,
  );
}

// Replace one section of one stage. Never silently skip a planned stop, alter
// a shared roadbook, or send an account id or a live GPS position to the router.
class Diversion {
  final RoadStage stage;
  final List<Location> avoid;
  final int from, to;
  Diversion._(this.stage, this.avoid, this.from, this.to);

  factory Diversion.forAlert(RoadReport report, RoadAlert alert) {
    final stage = report.stages[alert.stage];
    final notice = alert.notice;
    if (notice == null || notice.points.isEmpty || notice.points.length > 8) {
      throw _noRoute;
    }
    final hits = [for (final p in notice.points) ...stage.passes(p)];
    if (hits.isEmpty) throw _noRoute;
    final first = hits.reduce(math.min), last = hits.reduce(math.max);
    var left = math.max(0.0, first - 20000);
    var right = math.min(stage.meters.last, last + 20000);
    for (final stop in stage.track['schedule'] ?? const []) {
      final at = (stop['meters'] as num).toDouble();
      if (at <= first) left = math.max(left, at);
      if (at >= last) right = math.min(right, at);
    }
    final from = stage.meters.indexWhere((m) => m >= left);
    final to = stage.meters.lastIndexWhere((m) => m <= right);
    if (from < 0 ||
        from >= to ||
        stage.meters[from] >= first ||
        stage.meters[to] <= last) {
      throw _noRoute;
    }
    for (final stop in stage.track['schedule'] ?? const []) {
      if (stop['meters'] > stage.meters[from] &&
          stop['meters'] < stage.meters[to]) {
        throw _noRoute;
      }
    }
    if (stage.path[from].distance(stage.path[to]) < 30 ||
        stage.path[from].distance(stage.path[to]) > 149900 ||
        notice.points.any(
          (p) =>
              p.distance(stage.path[from]) <= 200 ||
              p.distance(stage.path[to]) <= 200,
        )) {
      throw _noRoute;
    }
    return Diversion._(stage, notice.points, from, to);
  }

  Data get request => {
    'start': stage.path[from].coordinates,
    'end': stage.path[to].coordinates,
    'profile': 'fast',
    'activity': ?stage.track['activity'],
    'kph': ?stage.track['kph'],
    'avoidHighways': stage.track['navigation']?['avoidHighways'] == true,
    'avoidTolls': stage.track['navigation']?['avoidTolls'] == true,
    'avoid': [for (final p in avoid) p.coordinates],
  };

  Data splice(Data leg) {
    if ((stage.track['activity'] ?? 'moto') != 'moto' && leg['cycle'] is! Map) {
      throw _noRoute;
    }
    final shape = [for (final p in leg['shape']) Location.read(p)];
    final seconds = leg['seconds'] as int;
    if (seconds <= 0 ||
        shape.length < 2 ||
        shape.length > 30000 ||
        shape.first.distance(stage.path[from]) > 25 ||
        shape.last.distance(stage.path[to]) > 25) {
      throw _noRoute;
    }
    // Keep exact GPX join points. Verify this final geometry again below.
    shape.first = stage.path[from];
    shape.last = stage.path[to];
    final replacement = jsonDecode(
      prepareReplay(
        geometry(
          [for (final p in shape) p.coordinates],
          properties: {'junctions': leg['junctions'] ?? []},
        ),
      ),
    ) as Data;
    final points = replacement['points'] as List;
    final a = stage.meters[from], b = stage.meters[to];
    final length = (points.last[2] as num).toDouble();
    final delta = length - (b - a);
    final old = stage.track['navigation']?['marks'] ?? const [];
    final schedule = stage.track['schedule'] as List?;
    final departure =
        stage.passage(a) +
        60 *
            (stage.stops.where((s) => s['at'] == a).firstOrNull?['pause']
                    as int? ??
                0);
    final shift = seconds - (stage.passage(b) - departure);
    final start = stage.passage(0);
    final result = <String, dynamic>{
      'activity': ?stage.track['activity'],
      'kph': ?stage.track['kph'],
      'points': [
        ...stage.track['points'].take(from),
        for (final p in points) [p[0], p[1], a + p[2]],
        for (final p in stage.track['points'].skip(to + 1))
          [p[0], p[1], p[2] + delta],
      ],
      'navigation': {
        'avoidHighways': request['avoidHighways'],
        'avoidTolls': request['avoidTolls'],
        'marks': [
          for (final m in old)
            if (m['at'] <= a) m,
          for (final m in replacement['navigation']?['marks'] ?? const [])
            {...m as Map, 'at': m['at'] + a},
          for (final m in old)
            if (m['at'] >= b) {...m as Map, 'at': m['at'] + delta},
        ],
      },
      'schedule': [
        for (final stop in schedule ?? const [])
          if (stop['meters'] <= a) stop,
        if (schedule == null) _anchor(0, 0, 'Départ'),
        if (a > 0 && schedule?.any((s) => s['meters'] == a) != true)
          _anchor(a, departure - start, 'Début de la variante'),
        if (to < stage.meters.length - 1 &&
            schedule?.any((s) => s['meters'] == b) != true)
          _anchor(
            b + delta,
            departure - start + seconds,
            'Retour sur le tracé',
          ),
        for (final stop in schedule ?? const [])
          if (stop['meters'] >= b)
            {
              ...stop as Map,
              'meters': stop['meters'] + delta,
              'arrival': stop['arrival'] + shift,
              'departure': stop['departure'] + shift,
            },
        if (schedule == null)
          _anchor(
            stage.meters.last + delta,
            stage.passage(stage.meters.last) - start + shift,
            'Arrivée',
          ),
      ],
    };
    return result;
  }

  Data _anchor(double at, int seconds, String name) => {
    'meters': at,
    'arrival': seconds,
    'departure': seconds,
    'pause': 0,
    'name': name,
  };
}

Data _splice((Diversion, Data) input) => input.$1.splice(input.$2);

Future<Detour> findDetour(
  RoadReport original,
  RoadAlert alert,
  Leg route,
  RouteWeather weather,
  Future<Data?> Function() bulletin,
) async {
  final diversion = Diversion.forAlert(original, alert);
  final stage = diversion.stage;
  final leg = await route(diversion.request);
  if (leg['unroutable'] == true) throw _noRoute;
  if (leg['error'] is String) throw FormatException(leg['error']);
  final updated = await compute(_splice, (diversion, leg));
  final start = stage.passage(0);
  final plan = RouteWeather.singleTrack(
    updated,
    'Variante · Étape ${alert.stage + 1}',
    DateTime.fromMillisecondsSinceEpoch(start * 1000),
    stageSeconds(updated),
  );
  final report = await inspectRoad(plan, weather, bulletin);
  if (report.published == null ||
      report.alerts.any((a) => a.blocking) ||
      diversion.avoid.any(
        (p) => report.stages.single.passes(p, radius: 200).isNotEmpty,
      )) {
    throw _noRoute;
  }
  final pause = (stage.stops.last['pause'] as int? ?? 0) * 60;
  return Detour(
    report,
    stageSeconds(updated) - (stage.passage(stage.meters.last) - start + pause),
    report.stages.single.meters.last - stage.meters.last,
    [for (final p in stage.path) p.coordinates],
    DateTime.now().millisecondsSinceEpoch ~/ 1000,
  );
}
