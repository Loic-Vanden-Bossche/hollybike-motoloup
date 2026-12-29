import 'dart:math' as math;

import 'guide_audio.dart';
import 'guide_detour.dart';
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
    if (original.cycling) ...{
      'activity': original.activity,
      'kph': original.kph,
    },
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
  GuideRoute _original;
  GuideRoute get original => _original;
  GuideSession(this._original);

  int? planVersion;

  // A personal return target never changes the event timetable. Persist it
  // with guidance so Android Auto handovers retain the remaining pause.
  int? returnDeadline;
  int pauseMillis = 0, returnMargin = 0;
  int? _restSince;

  int? spareMinutes(int eta) =>
      returnDeadline == null ? null : ((returnDeadline! - eta) / 60000).floor();
  // Keep the GPS stream, recording and last fix when Android Auto hands
  // navigation back to the phone. No instruction from the old leg survives.
  bool followPlan(GuideRoute route, int version, int now) {
    final last = fix;
    if (original.cycling ||
        route.cycling ||
        version <= 0 ||
        last == null ||
        !fresh(now) ||
        last.speed < 0 ||
        last.speed >= 1 ||
        moving ||
        uncertainGps ||
        arrived) {
      return false;
    }
    final ridden = fuelDistance;
    cancel();
    _local = _retreat = false;
    _original = route;
    planVersion = version;
    _detour = null;
    connector = null;
    _linkAt = _target = heading = gap = 0;
    _since = null;
    _backwards = _misses = 0;
    _progress = null;
    _spoken.clear();
    _arrivalSpoken = _approachingStart = _displaced = false;
    off = wrongWay = failed = false;
    _alignedPoint = null;
    _course = null;
    _roadHeading = 0;
    _awaitingFix = true;
    fix = null;
    accept(last, now);
    _extraRidden = ridden - at;
    return true;
  }

  // Sent only when a route changes. Kept in RAM for as long as the rider
  // has an active session. Never put this in notification extras or prefs.
  Map<String, Object> plan() => {
    'original': original.checkpoint(),
    'detour': ?_detour?.checkpoint(),
    'connector': ?connector?.checkpoint(),
  };

  Map<String, Object?> checkpoint() {
    final last = fix;
    return {
      'planVersion': ?planVersion,
      'returnDeadline': ?returnDeadline,
      if (pauseMillis > 0) 'pauseMillis': pauseMillis,
      if (returnMargin > 0) 'returnMargin': returnMargin,
      if (blocked.isNotEmpty) 'blocked': blocked.toList(),
      if (automaticLocal) 'automaticLocal': true,
      if (_local) 'local': true,
      if (_retreat) 'retreat': true,
      'progress': _progress,
      'target': _target,
      'linkAt': _linkAt,
      'extra': _extraRidden,
      'arrived': arrived,
      'waiting': awaitingFix,
      'since': _since,
      'misses': _misses,
      'backwards': _backwards,
      'off': off,
      'wrong': wrongWay,
      'heading': heading,
      'gap': gap,
      'approach': _approachingStart,
      'displaced': _displaced,
      'spoken': _spoken[next],
      'arrivalSpoken': _arrivalSpoken,
      if (last != null)
        'fix': [
          last.point.x,
          last.point.y,
          last.time,
          last.accuracy,
          last.speed,
          last.course,
        ],
    };
  }

  factory GuideSession.restore(Map plan, Map data) {
    final session = GuideSession(GuideRoute.restore(plan['original']))
      ..planVersion = data['planVersion'] as int?
      ..returnDeadline = data['returnDeadline'] as int?
      ..returnMargin = data['returnMargin'] as int? ?? 0
      ..pauseMillis = data['pauseMillis'] as int? ?? 0;
    session.blocked.addAll(
      (data['blocked'] as List? ?? const []).cast<String>(),
    );
    session.automaticLocal = data['automaticLocal'] == true;
    session._local = data['local'] == true;
    session._retreat = data['retreat'] == true;
    if (plan['detour'] case final Map detour) {
      session._detour = GuideDetour.restore(detour);
    }
    if (plan['connector'] case final Map link) {
      session.connector = GuideRoute.restore(link);
    }
    session
      .._progress = data['progress']
      .._target = data['target']
      .._linkAt = data['linkAt']
      .._extraRidden = data['extra']
      .._arrived = data['arrived']
      .._awaitingFix = data['waiting']
      .._since = data['since']
      .._misses = data['misses']
      .._backwards = data['backwards']
      ..off = data['off']
      ..wrongWay = data['wrong']
      ..heading = data['heading']
      ..gap = data['gap']
      .._approachingStart = data['approach']
      .._displaced = data['displaced']
      .._arrivalSpoken = data['arrivalSpoken'];
    if (data['fix'] case final List p) {
      session.fix = GuideFix(Location(p[0], p[1]), p[2], p[3], p[4], p[5]);
    }
    if (data['spoken'] case final int phase) {
      session._spoken[session.next] = phase;
    }
    return session;
  }

  GuideDetour? _detour;
  GuideDetour? get detour => _detour;
  GuideRoute get itinerary => _detour?.route ?? original;

  /// Do not credit a full tank just because a rider passed a station.
  double _extraRidden = 0;
  double get fuelDistance => at + _extraRidden;
  void resetFuelDistance() => _extraRidden = 0;

  bool canAddStop(int now) =>
      !original.cycling &&
      !arrived &&
      !moving &&
      fresh(now) &&
      fix!.speed >= 0 &&
      !uncertainGps &&
      !checkingDirection &&
      !off &&
      connector == null &&
      _detour == null;

  bool addStop(GuideDetour stop, int now) {
    if (!canAddStop(now) || stop.selection.entry + 10 < at) return false;
    _detour = stop;
    _progress = math.min(at, stop.selection.entry);
    _spoken.clear();
    cancel();
    return true;
  }

  bool removeStop() {
    final stop = _detour;
    if (stop == null || moving || arrived) return false;
    final progress = _progress ?? 0;
    _detour = null;
    connector = null;
    // Do not jump to the nearest street on a different pass through a loop.
    // Wait for a new fix before issuing instructions on the original route.
    if (progress > stop.selection.entry) {
      final match = original.nearest(
        fix!.point,
        near: (stop.selection.entry + stop.selection.exit) / 2,
        window: (stop.selection.exit - stop.selection.entry) / 2,
      );
      _progress = match.at;
      _extraRidden += math.max(0, progress - match.at);
    }
    _spoken.clear();
    suspend();
    return true;
  }

  // Session-only exclusions travel with the in-process handover. They
  // are neither stored in the account nor sent to the roadbook service.
  final blocked = <String>{};
  bool automaticLocal = false;
  bool outsideNetwork = false;
  bool _local = false, _retreat = false;
  bool get local => _local;
  bool get retreat => _retreat;
  double get plannedAt => _progress ?? 0;
  bool localReady(int now) =>
      fresh(now) &&
      !arrived &&
      !uncertainGps &&
      !moving &&
      fix!.speed >= 0 &&
      fix!.speed < 1 &&
      !checkingDirection &&
      detour == null;

  bool followLocal(
    GuideRoute route,
    double target,
    int now, {
    bool retreat = false,
  }) {
    if (!localReady(now) ||
        route.activity != original.activity ||
        !target.isFinite ||
        target < 0 ||
        target > itinerary.length ||
        (retreat && !original.cycling) ||
        route.length > 100000 ||
        route.path.first.distance(fix!.point) > 25 ||
        !retreat && route.path.last.distance(itinerary.point(target)) > 20) {
      return false;
    }
    cancel();
    _local = true;
    _retreat = retreat;
    connector = route;
    _linkAt = 0;
    _target = target;
    _alignedPoint = null;
    _spoken.clear();
    _misses = _backwards = 0;
    _since = null;
    off = wrongWay = failed = false;
    return true;
  }

  bool leaveLocal(int now) {
    if (!_local || moving || !fresh(now) || uncertainGps) return false;
    _local = _retreat = _arrived = _arrivalSpoken = false;
    connector = null;
    _spoken.clear();
    _extraRidden += _linkAt;
    suspend();
    return true;
  }

  GuideRoute? connector;
  GuideRoute get current => connector ?? itinerary;
  GuideFix? fix;
  double? _progress;
  double _linkAt = 0, _target = 0;
  double get returnAt => _target;
  double get at => connector == null ? _progress ?? 0 : _linkAt;
  double get remaining =>
      current.length -
      at +
      (connector == null || _retreat ? 0 : itinerary.length - _target);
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
  int? _stationarySince;
  bool get moving => original.cycling && fix != null
      ? _stationarySince == null || fix!.time - _stationarySince! < 3000
      : (fix?.speed ?? 0) > 1.5 || _displaced;

  bool controlsLocked(int now) =>
      moving || original.cycling && (!fresh(now) || uncertainGps);
  bool _displaced = false;
  bool _approachingStart = false;
  bool get approachingStart => _approachingStart && !_awaitingFix;
  double get startDistance => fix?.point.distance(itinerary.path.first) ?? 0;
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

  Iterable<GuideStop> get upcomingStops => itinerary.checkpoints.where(
    (s) =>
        s.at > (connector == null ? at : returnAt) + 12 &&
        (s.kind == 'fuel' ||
            s.at < itinerary.length - 1 && (s.pause > 0 || s.kind != 'via')),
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
    return math.max(distance, fix!.point.distance(current.path.last));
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
    if (distance >
        math.max(
          original.cycling ? 40 : 160,
          speed * (original.cycling ? 10 : 13),
        )) {
      if (!includeDistant) return special;
    } else {
      final phase =
          distance <= math.max(original.cycling ? 10 : 35, speed * 3.5) ? 2 : 1;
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
    if (original.cycling) {
      if (elapsed > 3 ||
          _awaitingFix ||
          _displaced ||
          p.accuracy <= 0 ||
          p.accuracy > 25 ||
          !p.speed.isFinite ||
          p.speed < 0 ||
          p.speed > .4) {
        _stationarySince = null;
      } else {
        _stationarySince ??=
            prev?.time == null || prev!.speed > .4 || prev.speed < 0
            ? p.time
            : prev.time;
      }
    }
    // Spend the pause budget only on confirmed, sustained stops. A GPS
    // outage, a short traffic light or a noisy fix is not a recorded pause.
    if (pauseMillis > 0) {
      if (prev == null ||
          elapsed > 10 ||
          _awaitingFix ||
          _displaced ||
          p.speed < 0 ||
          p.speed > .4 ||
          !p.speed.isFinite ||
          p.accuracy <= 0 ||
          p.accuracy > 25) {
        _restSince = null;
      } else {
        _restSince ??= p.time;
        if (p.time - _restSince! >= 30000) {
          pauseMillis = math.max(0, pauseMillis - (p.time - _restSince!));
          _restSince = p.time;
        }
      }
    }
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
        p.point.distance(itinerary.path.first) <
            math.min(35, itinerary.length / 3);
    var main = itinerary.nearest(
      p.point,
      near: starting ? 0 : near,
      course: course,
      window: starting ? math.min(60, itinerary.length / 2) : range,
    );
    if (near != null &&
        main.gap > tolerance &&
        (_misses >= 2 || connector != null)) {
      final global = itinerary.nearest(p.point, course: course);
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
      // A chosen bypass can run parallel to the original for kilometres.
      // Keep following it until its own endpoint, including an out-and-back
      // stop. A trace reversal ends at the intersection and never auto-merges.
      if (_retreat) {
        match = local;
        if (link.length - local.at < 14 &&
            p.point.distance(link.path.last) < 14) {
          _arrived = true;
          _linkAt = link.length;
          off = wrongWay = false;
          return true;
        }
      } else if (_local && ending && p.point.distance(link.path.last) < 20) {
        final resume = itinerary.nearest(p.point, near: _target, window: 40);
        if (resume.gap <= 24) {
          _extraRidden += (_progress ?? 0) + local.at - resume.at;
          match = main = resume;
          _local = false;
          connector = null;
          rejoined = true;
        } else {
          match = local;
        }
      } else if (!_local &&
          main.gap < 25 &&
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
        final stop = _detour;
        if (stop != null &&
            (main.at >= stop.resume - 1 ||
                stop.selection.exit == original.length && remaining < 22) &&
            main.at >= stop.pump &&
            main.gap <= 25) {
          // Restore the exact plan and its cues, even on a sparse GPX where
          // a single GPS sample can straddle the join.
          _progress = (main.at - stop.shift).clamp(0, original.length);
          _extraRidden += math.max(0, stop.shift);
          _detour = null;
          _spoken.clear();
          _notice = 'Retour sur le tracé';
        }
        if (remaining < math.min(22, itinerary.length / 3) &&
            next.direction == Direction.finish &&
            p.point.distance(itinerary.path.last) <= 22) {
          _arrived = true;
          _progress = itinerary.length;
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
    if (!fresh(now) ||
        uncertainGps ||
        _local ||
        !deviated ||
        pending != null ||
        now < _retryAfter) {
      return null;
    }
    final position = fix!.point;
    final here = _progress ?? itinerary.nearest(position).at;
    // Do not skip a planned break just because a parallel road is closer.
    final ahead = math.max(300.0, math.min(1800.0, gap * 1.25));
    final stop = itinerary.stops.where((s) => s > here + 12).firstOrNull;
    final target = _progress == null && here < 60
        ? 0.0
        : math.min(here + ahead, stop ?? itinerary.length);
    final end = itinerary.point(target);
    if (position.distance(end) < 20 || position.distance(end) > 150000) {
      failed = true;
      return null;
    }
    failed = false;
    _retryAfter = now + 30000;
    return pending = ReturnRequest(position, end, target, itinerary);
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
    if (!fresh(now) || uncertainGps || !deviated) return false;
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
    _local = _retreat = false;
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
