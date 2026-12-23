import 'dart:math' as math;

import 'guide_route.dart';

class GuideFix {
  final Location point;
  final int time;
  final double accuracy, speed, course;
  const GuideFix(this.point, this.time, this.accuracy, this.speed, this.course);
  bool valid(int now) =>
      now - time <= 10000 &&
      now - time >= -2000 &&
      accuracy.isFinite &&
      accuracy >= 0 &&
      accuracy <= 40 &&
      point.x.abs() <= 180 &&
      point.y.abs() <= 85;
}

class ReturnRequest {
  final Location start, end;
  final double target;
  final GuideRoute original;
  const ReturnRequest(this.start, this.end, this.target, this.original);
  Map<String, dynamic> get body => {
    'start': start.coordinates,
    'end': end.coordinates,
    'profile': 'fast',
    'avoidHighways': original.avoidHighways,
    'avoidTolls': original.avoidTolls,
  };
}

/// Keeps the planned route immutable. A return leg is temporary and is never
/// recorded as a change to the event, roadbook, or private ride.
class GuideSession {
  final GuideRoute original;
  GuideSession(this.original);
  GuideRoute? connector;
  GuideRoute get current => connector ?? original;
  GuideFix? fix;
  double? _progress;
  double _linkAt = 0, _target = 0;
  double get returnAt => _target;
  double get at => connector == null ? _progress ?? 0 : _linkAt;
  double get remaining =>
      current.length - at + (connector == null ? 0 : original.length - _target);
  bool get checkingDirection => _backwards > 0 && !wrongWay;
  bool get arrived =>
      !off &&
      !checkingDirection &&
      connector == null &&
      _progress != null &&
      remaining < 22;
  bool off = false, wrongWay = false;
  int? _since;
  int _misses = 0, _backwards = 0;
  double heading = 0, gap = 0;
  int _retryAfter = 0;
  ReturnRequest? pending;
  bool failed = false;
  bool fresh(int now) => fix?.valid(now) == true;
  bool get moving => (fix?.speed ?? 0) > 1.5 || _displaced;
  bool _displaced = false;
  int get _nextIndex {
    final cues = current.cues;
    var lo = 0, hi = cues.length - 1;
    while (lo < hi) {
      final i = (lo + hi) ~/ 2;
      if (cues[i].at + 4 < at) {
        lo = i + 1;
      } else {
        hi = i;
      }
    }
    return lo;
  }

  Maneuver get next => current.cues[_nextIndex];
  Maneuver? get following => current.cues.elementAtOrNull(_nextIndex + 1);

  Iterable<GuideStop> get upcomingStops => original.checkpoints.where(
    (s) =>
        s.at > (connector == null ? at : returnAt) + 12 &&
        (s.kind == 'fuel' ||
            s.at < original.length - 1 && (s.pause > 0 || s.kind != 'via')),
  );

  double get until => math.max(0, next.at - at);
  bool get deviated => off && _misses >= 3 && fix!.time - _since! >= 4000;
  final _spoken = <Maneuver, int>{};
  bool _arrivalSpoken = false;
  String? _notice;
  String? announcement() {
    final special = _notice;
    _notice = null;
    if (special != null) return special;
    if (off ||
        checkingDirection ||
        wrongWay ||
        fix == null ||
        _progress == null && connector == null) {
      return null;
    }
    if (arrived) {
      if (_arrivalSpoken) return null;
      _arrivalSpoken = true;
      return 'Vous êtes arrivé';
    }
    final cue = next;
    final speed = fix!.speed.isFinite ? fix!.speed.clamp(0, 40) : 0;
    final close = until <= math.max(35, speed * 3.5);
    if (!close && until > math.max(160, speed * 13)) return null;
    final phase = close ? 2 : 1;
    if ((_spoken[cue] ?? 0) >= phase) return null;
    _spoken[cue] = phase;
    final rounded = until < 100
        ? (until / 10).round() * 10
        : (until / 25).round() * 25;
    return until < 20 ? cue.spoken : 'Dans $rounded mètres, ${cue.spoken}';
  }

  bool accept(GuideFix p, int now) {
    final prev = fix;
    if (!p.valid(now) || prev != null && p.time <= prev.time) return false;
    final elapsed = prev == null
        ? double.infinity
        : (p.time - prev.time) / 1000;
    final delta = prev == null ? 0.0 : prev.point.distance(p.point);
    if (prev != null &&
        elapsed < 15 &&
        delta > elapsed * 85 + p.accuracy + prev.accuracy) {
      return false;
    }
    final moving = p.speed >= 2 && p.speed <= 100;
    _displaced =
        elapsed < 10 && delta > math.max(6, p.accuracy + (prev?.accuracy ?? 0));
    final course = moving && p.course >= 0 && p.course < 360
        ? p.course
        : _displaced && prev != null
        ? prev.point.heading(p.point)
        : null;
    fix = p;
    _notice = null;
    final tolerance = math.max(35.0, p.accuracy * 1.6);
    final range = math.max(190.0, delta * 2 + 55);
    final near = elapsed < 20 ? _progress : null;
    var main = original.nearest(
      p.point,
      near: near,
      course: course,
      window: range,
    );
    if ((main.gap > tolerance && (elapsed > 12 || _misses >= 2)) ||
        connector != null) {
      final global = original.nearest(p.point, course: course);
      if (global.gap + 10 < main.gap) main = global;
    }
    var match = main;
    var rejoined = false;
    if (connector != null) {
      final link = connector!;
      final local = link.nearest(
        p.point,
        near: _linkAt,
        course: course,
        window: range,
      );
      final ending = link.length - local.at < 35;
      if (main.gap < 25 &&
          (ending ||
              main.gap + 12 < local.gap ||
              (main.at - _target).abs() < 45)) {
        connector = null;
        rejoined = true;
      } else {
        match = local;
      }
    }
    gap = match.gap;
    if (course != null) {
      heading = course;
    } else if (prev == null) {
      heading = match.heading;
    }
    final reverse =
        course != null &&
        turnDelta(match.heading, course).abs() > 135 &&
        moving;
    _backwards = reverse && gap < tolerance
        ? (elapsed > 12 ? 1 : _backwards + 1)
        : 0;
    if (_backwards == 3) _notice = 'Vous roulez à l’opposé du tracé';
    wrongWay = _backwards >= 3;
    if (gap > tolerance || wrongWay) {
      if (elapsed > 12) {
        _since = null;
        _misses = 0;
      }
      final first = !deviated;
      _since ??= p.time;
      _misses++;
      off = true;
      if (deviated && first && !wrongWay) _notice = 'Vous avez quitté le tracé';
      return true;
    }
    if (rejoined || deviated && connector == null) {
      _notice = 'Retour sur le tracé';
    }
    off = false;
    _misses = 0;
    _since = null;
    pending = null;
    failed = false;
    if (!reverse) {
      if (connector == null) {
        _progress = main.at;
      } else {
        _linkAt = match.at;
      }
    }
    return true;
  }

  ReturnRequest? request(int now) {
    if (!fresh(now) || !deviated || pending != null || now < _retryAfter) {
      return null;
    }
    final position = fix!.point;
    final here = _progress ?? original.nearest(position).at;
    // Do not skip a planned break just because a parallel road is closer.
    final ahead = math.max(300.0, math.min(1800.0, gap * 1.25));
    final stop = original.stops.where((s) => s > here + 30).firstOrNull;
    final target = _progress == null && here < 60
        ? 0.0
        : math.min(here + ahead, stop ?? original.length);
    final end = original.point(target);
    if (position.distance(end) < 20 || position.distance(end) > 150000) {
      failed = true;
      return null;
    }
    failed = false;
    _retryAfter = now + 30000;
    return pending = ReturnRequest(position, end, target, original);
  }

  void cancel() {
    pending = null;
    _retryAfter = 0;
    _notice = null;
  }

  bool install(ReturnRequest request, GuideRoute? route, int now) {
    if (request != pending) return false;
    pending = null;
    if (!fresh(now) || !deviated) return false;
    if (route == null ||
        route.path.first.distance(request.start) > 45 ||
        route.path.last.distance(request.end) > 35 ||
        route.length > 100000 ||
        route.nearest(fix!.point).gap > 45) {
      failed = true;
      return false;
    }
    if (connector != null) {
      _spoken.removeWhere((m, _) => connector!.cues.contains(m));
    }
    connector = route;
    _target = request.target;
    _linkAt = route.nearest(fix!.point).at;
    _misses = 0;
    _backwards = 0;
    _since = null;
    off = wrongWay = failed = false;
    return true;
  }
}
