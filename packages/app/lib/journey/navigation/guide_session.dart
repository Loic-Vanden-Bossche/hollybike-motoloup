import 'dart:math' as math;

import 'guide_audio.dart';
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

/// One camera target for the street map and the offline renderer. The original
/// GPS fix is always retained for recording, arrival and rerouting.
typedef GuideCamera = ({
  Location center,
  double heading,
  double range,
  bool aligned,
  Location? approach,
});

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
  bool _arrived = false, _awaitingFix = true;
  bool get arrived => _arrived;
  bool get awaitingFix => _awaitingFix;
  bool off = false, wrongWay = false;
  int? _since;
  int _misses = 0, _backwards = 0;
  double heading = 0, gap = 0;
  int _retryAfter = 0;
  ReturnRequest? pending;
  bool failed = false;
  bool fresh(int now) => !_awaitingFix && fix?.valid(now) == true;
  bool get moving => (fix?.speed ?? 0) > 1.5 || _displaced;
  bool _displaced = false;
  bool _approachingStart = false;
  bool get approachingStart => _approachingStart && !_awaitingFix;
  double get startDistance => fix?.point.distance(original.path.first) ?? 0;
  bool get uncertainGps =>
      fix != null && (fix!.accuracy == 0 || fix!.accuracy > 25);
  Location? _alignedPoint;
  double? _course;
  double _roadHeading = 0;

  GuideCamera camera({required bool valid}) {
    final gps = fix?.point;
    final start = current.path.first;
    final live = valid && !_awaitingFix && !checkingDirection && gps != null;
    final approach = live && approachingStart;
    final aligned = live && _alignedPoint != null && !off && !arrived;
    return (
      center: approach
          ? start
          : aligned
          ? _alignedPoint!
          : gps ?? start,
      heading: gps == null || approach
          ? start.heading(current.point(25))
          : aligned
          ? _roadHeading
          : heading,
      range: approach
          ? 160.0
          : off
          ? (gap + 120).clamp(240.0, 1100.0)
          : until.clamp(160.0, 450.0),
      aligned: aligned,
      approach: approach ? gps : null,
    );
  }

  // The deviation detector allows time for GPS drift to settle. Its wider
  // tolerance must never pull the arrow across a parallel street.
  void _align(Match match) {
    final sample = fix!;
    if (match.ambiguous || uncertainGps) return;
    final course = _course;
    if (course != null && turnDelta(match.heading, course).abs() > 40) return;
    if (course == null && moving && match.gap > 4) return;
    // A compatible travel bearing gives additional evidence on a wide road.
    final radius = (sample.accuracy * 1.5).clamp(
      course == null ? 6.0 : 8.0,
      15.0,
    );
    if (match.gap > radius) return;
    final projected = current.point(match.at);
    // At a clipped search boundary the gap can be longitudinal. Never move a
    // rider forward to the start, around a corner, or back from the finish.
    final east = (sample.point.x - projected.x) * sample.point.eastScale;
    final north = (sample.point.y - projected.y) * 111195;
    final angle = match.heading * math.pi / 180;
    if ((east * math.sin(angle) + north * math.cos(angle)).abs() > 4) return;
    _alignedPoint = projected;
    _roadHeading = match.heading;
  }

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

  double get until {
    final cue = next;
    final distance = math.max(0.0, cue.at - at);
    if (cue.direction != Direction.finish ||
        arrived ||
        fix == null ||
        distance > 30) {
      return distance;
    }
    return math.max(distance, fix!.point.distance(original.path.last));
  }

  bool get deviated => off && _misses >= 3 && fix!.time - _since! >= 4000;
  final _spoken = <Maneuver, int>{};
  bool _arrivalSpoken = false;
  String? _notice;
  String? announcement({
    bool repeatTurn = false,
    bool alertsOnly = false,
    bool includeDistant = false,
  }) {
    final special = _notice;
    _notice = null;
    if (_awaitingFix || checkingDirection || fix == null) return null;
    if (off || wrongWay) {
      if (repeatTurn) {
        if (wrongWay) return 'Vous roulez à l’opposé du tracé';
        if (deviated) return 'Vous avez quitté le tracé';
      }
      return special;
    }
    if (_progress == null && connector == null) return null;
    if (arrived) {
      if (_arrivalSpoken) return null;
      _arrivalSpoken = true;
      return 'Vous êtes arrivé';
    }
    if (alertsOnly) return special;
    final cue = next;
    final distance = until;
    final speed = fix!.speed.isFinite ? fix!.speed.clamp(0, 40) : 0;
    // A requested reading far from the junction must not consume the
    // automatic approach prompt when the rider subsequently gets closer.
    if (distance > math.max(160, speed * 13)) {
      if (!includeDistant) return special;
    } else {
      final phase = distance <= math.max(35, speed * 3.5) ? 2 : 1;
      if (!repeatTurn && (_spoken[cue] ?? 0) >= phase) return special;
      _spoken[cue] = phase;
    }
    if (distance < 20) return cue.spoken;
    final step = distance < 100 ? 10 : 25;
    final rounded = (distance / step).round() * step;
    return 'Dans ${spokenDistance(rounded)}, ${cue.spoken}';
  }

  bool accept(GuideFix p, int now) {
    final prev = fix;
    if (!p.valid(now)) return false;
    // Allow a corrected clock to recover from a now impossible future fix.
    final clockReset = prev != null && prev.time > now + 2000;
    if (prev != null && p.time <= prev.time && !clockReset) return false;
    final elapsed = prev == null || clockReset
        ? double.infinity
        : (p.time - prev.time) / 1000;
    final delta = prev == null ? 0.0 : prev.point.distance(p.point);
    if (prev != null &&
        elapsed < 15 &&
        delta > elapsed * 85 + p.accuracy + prev.accuracy) {
      return false;
    }
    final hasSpeed = p.speed >= 2 && p.speed <= 100;
    _displaced =
        elapsed < 10 && delta > math.max(6, p.accuracy + (prev?.accuracy ?? 0));
    final course = hasSpeed && p.course >= 0 && p.course < 360
        ? p.course
        : _displaced && prev != null
        ? prev.point.heading(p.point)
        : null;
    // Evaluate the previous sample BEFORE changing the clock used by
    // deviated. With one fix per second the fourth-second edge is otherwise lost.
    final interrupted = _awaitingFix || elapsed > 10;
    final wasDeviated = !interrupted && deviated;
    final wasWrongWay = wrongWay;
    _awaitingFix = false;
    fix = p;
    _alignedPoint = null;
    _course = course;
    _approachingStart = false;
    _notice = null;
    if (course != null) heading = course;
    if (_arrived) return true;
    if (interrupted) {
      _misses = _backwards = 0;
      _since = null;
      pending = null;
    }
    // Two thresholds prevent repeated off/on announcements along the edge.
    final tolerance = wasDeviated && !wasWrongWay
        ? math.max(25.0, p.accuracy)
        : math.max(35.0, p.accuracy * 1.6);
    final range = math.max(60.0, delta * 1.7 + 25);
    final retain = !interrupted || course == null && delta < 25;
    final near = retain ? _progress : null;
    // At a loop's common start and finish a few metres of GPS drift can
    // put a stationary rider on the final street before the first turn.
    final starting =
        _progress == null &&
        connector == null &&
        p.point.distance(original.path.first) <
            math.min(35, original.length / 3);
    var main = original.nearest(
      p.point,
      near: starting ? 0 : near,
      course: course,
      window: starting ? math.min(60, original.length / 2) : range,
    );
    if (near != null &&
        main.gap > tolerance &&
        (_misses >= 2 || connector != null)) {
      final global = original.nearest(p.point, course: course);
      if (global.gap + 10 < main.gap) main = global;
    }
    var match = main;
    var rejoined = false;
    if (connector != null) {
      final link = connector!;
      final local = link.nearest(
        p.point,
        near: retain ? _linkAt : null,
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
    if (course == null && prev == null) {
      heading = match.heading;
    }
    // Standing still does not confirm that a rider has turned around.
    final reverse = course == null
        ? !interrupted && wasWrongWay
        : turnDelta(match.heading, course).abs() > 135;
    _backwards = reverse && gap < tolerance ? _backwards + 1 : 0;
    if (_backwards == 3) _notice = 'Vous roulez à l’opposé du tracé';
    wrongWay = _backwards >= 3;
    // The wider hysteresis corridor is for an established ride. It cannot
    // confirm a first fix on a parallel road just beyond the departure zone.
    final notJoined =
        _progress == null &&
        connector == null &&
        !starting &&
        gap > math.max(15, p.accuracy);
    if (gap > tolerance || wrongWay || notJoined) {
      _since ??= p.time;
      _misses++;
      off = true;
      if (deviated && !wasDeviated && !wrongWay) {
        _notice = 'Vous avez quitté le tracé';
      }
      return true;
    }
    if (!reverse) _align(match);
    // The first fix can arrive on a driveway or while riding past the
    // start on a parallel street. Neither confirms the first turn.
    if (starting && !reverse && gap > 5 && _alignedPoint == null) {
      _approachingStart = true;
      off = true;
      _misses = 0;
      _since = null;
      pending = null;
      failed = false;
      return true;
    }
    off = false;
    _misses = 0;
    _since = null;
    pending = null;
    failed = false;
    if (!reverse) {
      if (connector == null) {
        _progress = main.at;
        if (remaining < math.min(22, original.length / 3) &&
            next.direction == Direction.finish &&
            p.point.distance(original.path.last) <= 22) {
          _arrived = true;
          _progress = original.length;
        }
      } else {
        _linkAt = match.at;
      }
      if (rejoined || wasDeviated && connector == null) {
        _notice = 'Retour sur le tracé';
        _spoken.remove(next);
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
    final stop = original.stops.where((s) => s > here + 12).firstOrNull;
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

  /// Keep progress and the movement lock through a tunnel or interruption.
  /// Directions and return requests need a new, accepted position.
  void suspend() {
    if (!_awaitingFix && !arrived && !off) _spoken.remove(next);
    _awaitingFix = true;
    cancel();
  }

  bool install(ReturnRequest request, GuideRoute? route, int now) {
    if (request != pending) return false;
    pending = null;
    if (!fresh(now) || !deviated) return false;
    final match = route?.nearest(fix!.point);
    if (route == null ||
        route.path.first.distance(request.start) > 45 ||
        route.path.last.distance(request.end) > 35 ||
        route.length > 100000 ||
        match!.gap > 45) {
      failed = true;
      return false;
    }
    if (connector != null) {
      _spoken.removeWhere((m, _) => connector!.cues.contains(m));
    }
    connector = route;
    _target = request.target;
    _linkAt = match.at;
    gap = match.gap;
    _alignedPoint = null;
    _align(match);
    _misses = 0;
    _backwards = 0;
    _since = null;
    off = wrongWay = failed = false;
    return true;
  }
}
