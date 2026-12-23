import 'dart:math' as math;

/// WGS84 longitude / latitude. Distances from the start are in metres.
class Location {
  final double x, y;
  const Location(this.x, this.y);
  factory Location.read(List row) {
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

typedef Match = ({double at, double gap, double heading});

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
  late final List<double> stops = [
    for (final stop in checkpoints)
      if (stop.pause > 0) stop.at,
  ];
  final List<Maneuver> cues = [];
  double get length => distances.last;
  GuideRoute._(
    this.path,
    this.distances,
    this.avoidTolls,
    this.avoidHighways,
    this.checkpoints,
  );

  factory GuideRoute.read(Map track, {bool connector = false}) {
    final points = track['points'] as List;
    if (points.length < 2 || points.length > 90000) {
      throw const FormatException('Tracé incomplet');
    }
    final path = <Location>[];
    final distances = <double>[];
    for (final List row in points) {
      final point = Location.read(row);
      final at = (row[2] as num).toDouble();
      if (!at.isFinite ||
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
    final route = GuideRoute._(
      path,
      distances,
      nav?['avoidTolls'] == true,
      nav?['avoidHighways'] == true,
      stops,
    );
    route._build(nav?['marks'] as List? ?? const []);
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

  double _angle(double at) {
    final middle = point(at);
    return turnDelta(
      point(at - 24).heading(middle),
      middle.heading(point(at + 24)),
    );
  }

  void _build(List marks) {
    // At crossings, prefer road changes from the router. A bend in raw GPX
    // geometry alone must never be announced as an instruction to leave a road.
    for (final mark in marks) {
      final at = (mark['at'] as num).toDouble();
      if (at <= 3 ||
          at > length - 8 ||
          cues.isNotEmpty && at - cues.last.at < 10) {
        continue;
      }
      final road = (mark['road'] as String).trim();
      final angle = _angle(at), left = angle < 0;
      final direction = switch (angle.abs()) {
        _ when mark['circle'] == true => Direction.circle,
        >= 125 => left ? Direction.sharpLeft : Direction.sharpRight,
        >= 48 => left ? Direction.left : Direction.right,
        >= 22 => left ? Direction.bearLeft : Direction.bearRight,
        _ => Direction.straight,
      };
      if (direction == Direction.straight && road.isEmpty) continue;
      cues.add(Maneuver(at, direction, road: road));
    }
    var cursor = 0;
    final bends = <Maneuver>[];
    var strength = 0.0;
    for (final at in distances.skip(1)) {
      if (at < 12 || at > length - 18) continue;
      while (cursor < cues.length &&
          cues[cursor].at <
              at - (cues[cursor].direction == Direction.circle ? 115 : 44)) {
        cursor++;
      }
      if (cursor < cues.length && cues[cursor].at <= at + 44) continue;
      final angle = _angle(at);
      if (angle.abs() < 42) continue;
      if (bends.isNotEmpty && at - bends.last.at < 60) {
        if (angle.abs() <= strength) continue;
        bends.removeLast();
      }
      strength = angle.abs();
      final left = angle < 0;
      final direction = strength > 108
          ? (left ? Direction.sharpLeft : Direction.sharpRight)
          : (left ? Direction.left : Direction.right);
      bends.add(Maneuver(at, direction, estimated: true));
    }
    cues.addAll(bends);
    cues.sort((a, b) => a.at.compareTo(b.at));
  }

  /// Use travel continuity to break ties on parallel lanes, loops and
  /// crossings. Do not snap the displayed position onto the route.
  Match nearest(
    Location p, {
    double? near,
    double? course,
    double window = 240,
  }) {
    final east = p.eastScale;
    double best = double.infinity;
    late Match match;
    final first = near == null ? 0 : segment(near - window);
    final last = near == null ? path.length - 2 : segment(near + window);
    for (var i = first; i <= last; i++) {
      final a = path[i], b = path[i + 1];
      final x = (p.x - a.x) * east, y = (p.y - a.y) * 111195;
      final dx = (b.x - a.x) * east, dy = (b.y - a.y) * 111195;
      final norm = dx * dx + dy * dy;
      if (norm == 0) continue;
      final t = ((x * dx + y * dy) / norm).clamp(0.0, 1.0);
      final u = x - t * dx, v = y - t * dy;
      final sq = u * u + v * v;
      if (sq >= best * best) continue;
      final at = distances[i] + t * (distances[i + 1] - distances[i]);
      final gap = math.sqrt(sq);
      final heading = math.atan2(dx, dy) * 180 / math.pi;
      final bias = course == null ? 0 : turnDelta(course, heading).abs() / 9;
      final score = gap + bias + (near == null ? 0 : (near - at).abs() * .035);
      if (score >= best) continue;
      best = score;
      match = (at: at, gap: gap, heading: heading);
    }
    return match;
  }
}
