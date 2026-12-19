import 'dart:convert';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';

typedef Point = List<double>;
typedef Leg = Future<Map<String, dynamic>> Function(Map<String, dynamic>);
typedef Stations = Future<Map<String, dynamic>?> Function(List<dynamic>);

double metersBetween(Point a, Point b) =>
    Geolocator.distanceBetween(a[1], a[0], b[1], b[0]);

Point? coordinates(Object? raw) {
  if (raw is! List || raw.length < 2 || raw[0] is! num || raw[1] is! num) {
    return null;
  }
  final x = (raw[0] as num).toDouble(), y = (raw[1] as num).toDouble();
  if (!x.isFinite || !y.isFinite || x.abs() > 180 || y.abs() > 85) return null;
  return [x, y];
}

String geometry(
  List<Point> path, {
  Map<String, dynamic> properties = const {},
}) => jsonEncode({
  'type': 'Feature',
  'properties': properties,
  'geometry': {'type': 'LineString', 'coordinates': path},
});

/// A parked bike may restart a few metres away. Longer gaps are separate
/// stages so neither replay nor club routes invent a road across a pause.
List<List<Point>> sections(List<Point> path, List<int> breaks) {
  final cuts =
      breaks
          .where(
            (i) =>
                i > 0 &&
                i < path.length &&
                metersBetween(path[i - 1], path[i]) > 100,
          )
          .toSet()
          .toList()
        ..sort();
  final result = <List<Point>>[];
  var start = 0;
  for (final end in [...cuts, path.length]) {
    if (end - start >= 2) {
      final line = path.sublist(start, end);
      if (line.any((p) => p[0] != line.first[0] || p[1] != line.first[1])) {
        result.add(line);
      }
    }
    start = end;
  }
  return result;
}

enum SoloMode { free, destination, loop }

class SoloPlan {
  final SoloMode mode;
  final String title;
  final List<Point> path;
  final int meters, seconds;
  final List junctions;
  const SoloPlan(
    this.mode,
    this.title,
    this.path,
    this.meters,
    this.seconds, [
    this.junctions = const [],
  ]);

  String get route => geometry(
    path,
    properties: {
      'junctions': junctions,
      'avoidHighways': mode == SoloMode.loop,
      'avoidTolls': mode == SoloMode.loop,
    },
  );
  const SoloPlan.free() : this(SoloMode.free, 'Balade libre', const [], 0, 0);

  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'title': title,
    'path': path,
    'meters': meters,
    'seconds': seconds,
    'junctions': junctions,
  };

  factory SoloPlan.read(Map data) => SoloPlan(
    SoloMode.values.byName(data['mode']),
    data['title'],
    [for (final p in data['path']) coordinates(p)!],
    data['meters'],
    data['seconds'],
    data['junctions'] ?? const [],
  );
}

class SoloPlanner {
  final Leg route;
  final Stations stations;
  const SoloPlanner(this.route, this.stations);

  Future<SoloPlan> destination(Point from, Point to, String name) =>
      _calculate([from, to], name, false);

  // The station catalogue supplies waypoints on accessible roads instead of
  // guessing a destination in a field. No stop or fill-up is imposed.
  Future<SoloPlan> loop(Point from, int km, int variant) async {
    final side = km * 1000 / 4;
    Point target(double bearing) => [
      from[0] +
          math.sin(bearing) *
              side /
              (111195 * math.cos(from[1] * math.pi / 180)),
      from[1] + math.cos(bearing) * side / 111195,
    ];
    final angle = variant * math.pi / 2;
    final ring = List.generate(12, (i) => target(angle + i * math.pi / 6));
    final result = await stations([
      for (final p in ring) [for (final x in p) (x * 100).round() / 100],
    ]);
    if (result == null) {
      throw const FormatException(
        'Les points de passage sont indisponibles. Vérifiez la connexion.',
      );
    }
    final points = <Point>[
      for (final s in result['stations'] as List)
        if (s['highway'] != true) ?coordinates(s['point']),
    ];
    final candidates = points.where((p) {
      final d = metersBetween(from, p);
      return d >= side * .48 && d <= side * 1.65;
    }).toList();
    for (final i in [0, 4, 8]) {
      final a = _nearest(candidates, ring[i], side * .7);
      if (a == null) continue;
      final b = _nearest(
        candidates.where((p) => metersBetween(p, a) >= side * .65),
        ring[i + 2],
        side * .7,
      );
      if (b == null) continue;
      try {
        final plan = await _calculate(
          [from, a, b, from],
          'Boucle de $km km',
          true,
        );
        if (plan.meters > km * 1600 || plan.meters < km * 550) continue;
        return SoloPlan(
          SoloMode.loop,
          'Boucle de ${(plan.meters / 1000).round()} km',
          plan.path,
          plan.meters,
          plan.seconds,
          plan.junctions,
        );
      } on _Unroutable {
        continue;
      }
    }
    throw const FormatException(
      'Pas de boucle compatible par ici. Essayez une autre distance ou direction.',
    );
  }

  Point? _nearest(Iterable<Point> choices, Point target, double limit) {
    Point? best;
    for (final p in choices) {
      final d = metersBetween(p, target);
      if (d < limit) {
        best = p;
        limit = d;
      }
    }
    return best;
  }

  Future<SoloPlan> _calculate(List<Point> stops, String name, bool loop) async {
    final path = <Point>[];
    final junctions = <Map<String, dynamic>>[];
    int meters = 0, seconds = 0;
    for (var i = 1; i < stops.length; i++) {
      final start = path.isEmpty ? stops.first : path.last;
      final end = loop && i == stops.length - 1 ? path.first : stops[i];
      final distance = metersBetween(start, end);
      if (distance < 20 || distance > 150000) {
        throw const FormatException(
          'Choisissez une destination entre 20 m et 150 km à vol d’oiseau.',
        );
      }
      final data = await route({
        'start': start,
        'end': end,
        'profile': loop ? 'winding' : 'fast',
        'avoidHighways': loop,
        'avoidTolls': loop,
      });
      if (data['error'] != null) {
        if (data['unroutable'] == true) throw _Unroutable(data['error']);
        throw FormatException(data['error']);
      }
      final raw = data['shape'];
      if (raw is! List ||
          raw.length < 2 ||
          raw.length > 30000 ||
          data['meters'] is! int ||
          data['seconds'] is! int ||
          data['meters'] <= 0 ||
          data['seconds'] <= 0) {
        throw const FormatException('Tracé routier incomplet.');
      }
      final line = raw.map(coordinates).nonNulls.toList();
      if (line.length != raw.length ||
          metersBetween(line.first, start) > (path.isEmpty ? 151 : 5) ||
          metersBetween(line.last, end) >
              (loop && i == stops.length - 1 ? 5 : 151)) {
        throw const _Unroutable(
          'Impossible de relier ces points par la route.',
        );
      }
      final offset = path.isEmpty ? 0 : path.length - 1;
      if (data['junctions'] case final List marks) {
        for (final mark in marks.whereType<Map<String, dynamic>>()) {
          final index = mark['index'];
          if (index is int && index > 0 && index < line.length - 1) {
            junctions.add({...mark, 'index': offset + index});
          }
        }
      }
      path.addAll(line.skip(path.isEmpty ? 0 : 1));
      meters += data['meters'] as int;
      seconds += data['seconds'] as int;
    }
    return SoloPlan(
      loop ? SoloMode.loop : SoloMode.destination,
      name,
      path,
      meters,
      seconds,
      junctions,
    );
  }
}

class _Unroutable extends FormatException {
  const _Unroutable(super.message);
}
