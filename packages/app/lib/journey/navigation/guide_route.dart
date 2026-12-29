import 'dart:typed_data';

import 'cycle_guidance.dart';

import 'dart:math' as math;

/// WGS84 longitude / latitude. Distances from the start are in metres.
class Location {
  final double x, y;
  const Location(this.x, this.y);
  factory Location.read(List row) {
    if (row.length < 2 || row[0] is! num || row[1] is! num) {
      throw const FormatException('Position invalide');
    }
    final x = (row[0] as num).toDouble(), y = (row[1] as num).toDouble();
    if (!x.isFinite || !y.isFinite || x.abs() > 180 || y.abs() > 85) {
      throw const FormatException('Position invalide');
    }
    return Location(x, y);
  }
  List<double> get coordinates => [x, y];
  double get eastScale => 111195 * math.cos(y * math.pi / 180);
  double distance(Location b) {
    final dx = (x - b.x) * eastScale, dy = (y - b.y) * 111195;
    return math.sqrt(dx * dx + dy * dy);
  }

  double heading(Location b) =>
      math.atan2((b.x - x) * eastScale, (b.y - y) * 111195) * 180 / math.pi;
  Location to(Location b, double t) =>
      Location(x + (b.x - x) * t, y + (b.y - y) * t);
}

double turnDelta(double from, double to) => (to - from + 540) % 360 - 180;

enum Direction {
  straight,
  left,
  right,
  bearLeft,
  bearRight,
  sharpLeft,
  sharpRight,
  turnBack,
  circle,
  finish,
  merge,
}

class Maneuver {
  final double at;
  final Direction direction;
  final String road;
  final bool estimated;
  const Maneuver(
    this.at,
    this.direction, {
    this.road = '',
    this.estimated = false,
  });
  String get label => switch (direction) {
    Direction.straight => 'Continuez tout droit',
    Direction.left => estimated ? 'Virage à gauche' : 'Tournez à gauche',
    Direction.right => estimated ? 'Virage à droite' : 'Tournez à droite',
    Direction.bearLeft => 'Serrez à gauche',
    Direction.bearRight => 'Serrez à droite',
    Direction.sharpLeft => 'Virage serré à gauche',
    Direction.sharpRight => 'Virage serré à droite',
    Direction.turnBack => 'Demi-tour sur le tracé',
    Direction.circle => 'Au giratoire',
    Direction.finish => 'Arrivée',
    Direction.merge => 'Retour sur le tracé',
  };
  String get spoken {
    if (direction == Direction.circle) {
      return road.isEmpty
          ? 'Giratoire, suivez le tracé'
          : 'Au giratoire, direction $road';
    }
    return road.isEmpty ? label : '$label, $road';
  }
}

typedef Match = ({double at, double gap, double heading, bool ambiguous});

class GuideStop {
  final double at;
  final String name, kind;
  final int pause;
  final int? seconds;

  const GuideStop(this.at, this.name, this.kind, this.pause, this.seconds);

  String get label => name.isNotEmpty
      ? name
      : switch (kind) {
          'fuel' => 'Station-service',
          'food' => 'Repas',
          'view' => 'Point de vue',
          _ => 'Pause du roadbook',
        };
}

class GuideRoute {
  final List<Location> path;
  final List<double> distances;
  final bool avoidTolls, avoidHighways;
  final List<GuideStop> checkpoints;
  final String activity;
  final double kph;
  final CycleElevation? elevation;
  bool get cycling => activity != 'moto';
  late final List<double> stops = [
    for (final stop in checkpoints)
      if (stop.pause > 0 || stop.kind == 'fuel') stop.at,
  ];
  final List<Maneuver> cues = [];
  double get length => distances.last;
  GuideRoute._(
    this.path,
    this.distances,
    this.avoidTolls,
    this.avoidHighways,
    this.checkpoints,
    this.activity,
    this.kph,
    this.elevation,
  );

  // Private, in-process checkpoint. Preserve the computed turns instead of
  // repeating junction inference on an Android lifecycle transition.
  Map<String, Object> checkpoint() {
    final points = Float64List(path.length * 3);
    for (var i = 0; i < path.length; i++) {
      points[3 * i] = path[i].x;
      points[3 * i + 1] = path[i].y;
      points[3 * i + 2] = distances[i];
    }
    return {
      'points': points,
      if (cycling) 'activity': activity,
      if (cycling) 'kph': kph,
      if (elevation != null) 'elevation': elevation!.samples,
      'avoidTolls': avoidTolls,
      'avoidHighways': avoidHighways,
      'stops': [
        for (final s in checkpoints) [s.at, s.name, s.kind, s.pause, s.seconds],
      ],
      'cues': [
        for (final c in cues) [c.at, c.direction.name, c.road, c.estimated],
      ],
    };
  }

  factory GuideRoute.restore(Map data) {
    final points = data['points'] as Float64List;
    if (points.length < 6 || points.length > 270000 || points.length % 3 != 0) {
      throw const FormatException('Parcours interrompu');
    }
    final activity = data['activity'] as String? ?? 'moto';
    final route = GuideRoute._(
      [
        for (var i = 0; i < points.length; i += 3)
          Location(points[i], points[i + 1]),
      ],
      [for (var i = 2; i < points.length; i += 3) points[i]],
      data['avoidTolls'],
      data['avoidHighways'],
      [for (final s in data['stops']) GuideStop(s[0], s[1], s[2], s[3], s[4])],
      activity,
      cycleSpeed(activity, data['kph']),
      CycleElevation.read(data['elevation']),
    );
    for (final c in data['cues']) {
      route.cues.add(
        Maneuver(
          c[0],
          Direction.values.byName(c[1]),
          road: c[2],
          estimated: c[3],
        ),
      );
    }
    if (route.cues.isEmpty || route.length <= 0) throw const FormatException();
    return route;
  }

  factory GuideRoute.read(Map track, {bool connector = false}) {
    final points = track['points'];
    if (points is! List || points.length < 2 || points.length > 90000) {
      throw const FormatException('Tracé incomplet');
    }
    final path = <Location>[];
    final distances = <double>[];
    for (final row in points) {
      if (row is! List || row.length < 3 || row[2] is! num) {
        throw const FormatException('Tracé invalide');
      }
      final point = Location.read(row);
      final at = (row[2] as num).toDouble();
      if (!at.isFinite ||
          path.isNotEmpty && path.last.x == point.x && path.last.y == point.y ||
          (distances.isEmpty ? at != 0 : at <= distances.last)) {
        throw const FormatException('Tracé invalide');
      }
      distances.add(at);
      path.add(point);
    }
    final nav = track['navigation'] as Map?;
    final stops = <GuideStop>[];
    for (final stop in (track['schedule'] as List? ?? const [])) {
      if (stop is! Map || stop['meters'] is! num) continue;
      final at = (stop['meters'] as num).toDouble();
      if (!at.isFinite ||
          at < 0 ||
          at > distances.last + 1 ||
          stops.isNotEmpty && at <= stops.last.at) {
        continue;
      }
      stops.add(
        GuideStop(
          at,
          (stop['name'] as String? ?? '').trim(),
          stop['kind'] as String? ?? 'via',
          (stop['pause'] as int? ?? 0).clamp(0, 360),
          stop['arrival'] as int?,
        ),
      );
    }
    final activity = track['activity'] as String? ?? 'moto';
    final metrics = track['metrics'];
    final altitude = activity != 'moto' && metrics is List
        ? metrics
              .whereType<Map>()
              .where((entry) => entry['label'] == 'Altitude')
              .firstOrNull
        : null;
    final route = GuideRoute._(
      path,
      distances,
      nav?['avoidTolls'] == true,
      nav?['avoidHighways'] == true,
      stops,
      activity,
      cycleSpeed(activity, track['kph']),
      CycleElevation.read(altitude?['values']),
    );
    final marks = nav?['marks'];
    route._build(marks is List ? marks : const []);
    route.cues.add(
      Maneuver(route.length, connector ? Direction.merge : Direction.finish),
    );
    return route;
  }

  int segment(double at) {
    var lo = 0, hi = distances.length - 1;
    while (lo + 1 < hi) {
      final mid = (lo + hi) ~/ 2;
      if (distances[mid] <= at) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  Location point(double at) {
    final i = segment(at);
    final t = ((at - distances[i]) / (distances[i + 1] - distances[i])).clamp(
      0.0,
      1.0,
    );
    return path[i].to(path[i + 1], t);
  }

  double _angle(double at, {double before = 24, double after = 24}) {
    final middle = point(at);
    return turnDelta(
      point(at - before).heading(middle),
      middle.heading(point(at + after)),
    );
  }

  Direction _turn(double at, double angle, {required bool estimated}) {
    // At an out-and-back waypoint the sign of a 180° change is arbitrary.
    // Check both arms near the vertex to distinguish a real switchback.
    if (angle.abs() >= 177) {
      final span = math.min(12.0, math.min(at, length - at));
      if (point(at - span).distance(point(at + span)) < span * .06) {
        return Direction.turnBack;
      }
    }
    final left = angle < 0;
    if (angle.abs() >= (estimated ? 108 : 125)) {
      return left ? Direction.sharpLeft : Direction.sharpRight;
    }
    if (estimated || angle.abs() >= 48) {
      return left ? Direction.left : Direction.right;
    }
    if (angle.abs() >= 22) {
      return left ? Direction.bearLeft : Direction.bearRight;
    }
    return Direction.straight;
  }

  void _build(List marks) {
    // At crossings, prefer road changes from the router. A bend in raw GPX
    // geometry alone must never be announced as an instruction to leave a road.
    final junctions = <({double at, String road, bool circle})>[];
    for (final mark in marks.whereType<Map>()) {
      if (mark['at'] is! num || mark['road'] is! String) continue;
      final at = (mark['at'] as num).toDouble();
      if (!at.isFinite ||
          at <= 3 ||
          at > length - 8 ||
          junctions.isNotEmpty && at - junctions.last.at < 10) {
        continue;
      }
      junctions.add((
        at: at,
        road: (mark['road'] as String).trim(),
        circle: mark['circle'] == true,
      ));
    }
    for (final (i, mark) in junctions.indexed) {
      final (:at, :road, :circle) = mark;
      // On a staggered crossing the next turn can already be within 24 m.
      final angle = _angle(
        at,
        before: i == 0 ? 24 : math.min(24.0, at - junctions[i - 1].at),
        after: i + 1 == junctions.length
            ? 24
            : math.min(24.0, junctions[i + 1].at - at),
      );
      final direction = circle
          ? Direction.circle
          : _turn(at, angle, estimated: false);
      if (direction == Direction.straight && road.isEmpty) continue;
      cues.add(Maneuver(at, direction, road: road));
    }
    var cursor = 0;
    final bends = <Maneuver>[];
    var previous = 0.0;
    for (final at in distances.skip(1)) {
      if (at < 12 || at > length - 18) continue;
      while (cursor < cues.length &&
          cues[cursor].at <
              at - (cues[cursor].direction == Direction.circle ? 115 : 44)) {
        cursor++;
      }
      if (cursor < cues.length && cues[cursor].at <= at + 44) continue;
      var angle = _angle(at);
      final local = angle.abs();
      if (local < 24) continue;
      // A smoothly sampled hairpin can turn less than 42° locally even
      // though its two approaches run in opposite directions. Do not
      // combine two isolated right angles into one sharp turn.
      if (local < 108 &&
          (local < 80 ||
              _angle(at, before: 12, after: 12).abs() < local * .8)) {
        final wide = _angle(at, before: 96, after: 96);
        if (wide.sign == angle.sign && wide.abs() >= 108) angle = wide;
      }
      if (angle.abs() < 42) continue;
      final direction = _turn(at, angle, estimated: true);
      // Keep the apex of a continuous bend, but retain distinct turns
      // separated by a straight or a change of side on a chicane.
      final strength = local * .9 + angle.abs() * .1;
      if (bends.isNotEmpty) {
        final last = bends.last;
        final gap = at - last.at;
        if (gap < 18 ||
            gap < 60 &&
                angle.sign == previous.sign &&
                (strength < 80 ||
                    previous.abs() < 80 ||
                    _angle(at - gap / 2, before: 10, after: 10).abs() >= 10)) {
          if (last.direction == Direction.turnBack ||
              direction != Direction.turnBack && strength <= previous.abs()) {
            continue;
          }
          bends.removeLast();
        }
      }
      previous = angle.sign * strength;
      bends.add(Maneuver(at, direction, estimated: true));
    }
    cues.addAll(bends);
    cues.sort((a, b) => a.at.compareTo(b.at));
  }

  /// Use travel continuity to break ties on parallel lanes and crossings.
  /// A close second pass is useful for progress but too uncertain to align
  /// the camera. Nearby samples on the same road are a single candidate.
  Match nearest(
    Location p, {
    double? near,
    double? course,
    double window = 240,
  }) {
    final east = p.eastScale;
    double best = double.infinity;
    late double bestAt, bestGap, bestHeading;
    var competing = double.infinity;
    const margin = 4.0;
    final from = near == null ? 0.0 : (near - window).clamp(0.0, length);
    final to = near == null ? length : (near + window).clamp(0.0, length);
    final first = near == null ? 0 : segment(from);
    final last = near == null ? path.length - 2 : segment(to);
    for (var i = first; i <= last; i++) {
      final a = path[i], b = path[i + 1];
      final x = (p.x - a.x) * east, y = (p.y - a.y) * 111195;
      final dx = (b.x - a.x) * east, dy = (b.y - a.y) * 111195;
      final norm = dx * dx + dy * dy;
      if (norm == 0) continue;
      // Long, sparse GPX segments may extend far beyond the search window.
      // Clip the projection too, not just the indices of candidate segments.
      final span = distances[i + 1] - distances[i];
      final t = ((x * dx + y * dy) / norm).clamp(
        i == first ? (from - distances[i]) / span : 0.0,
        i == last ? (to - distances[i]) / span : 1.0,
      );
      final u = x - t * dx, v = y - t * dy;
      final sq = u * u + v * v;
      if (sq > (best + margin) * (best + margin)) continue;
      final at = distances[i] + t * span;
      final gap = math.sqrt(sq);
      final heading = math.atan2(dx, dy) * 180 / math.pi;
      final bias = course == null ? 0 : turnDelta(course, heading).abs() / 9;
      final score = gap + bias + (near == null ? 0 : (near - at).abs() * .035);
      if (best.isFinite && (bestAt - at).abs() > 25) {
        competing = score < best ? best : math.min(competing, score);
      }
      if (score >= best) continue;
      best = score;
      bestAt = at;
      bestGap = gap;
      bestHeading = heading;
    }
    return (
      at: bestAt,
      gap: bestGap,
      heading: bestHeading,
      ambiguous: competing <= best + margin,
    );
  }
}
