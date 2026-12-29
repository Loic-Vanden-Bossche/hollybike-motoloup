import 'dart:convert';
import 'dart:math' as math;

import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_receive_position.dart';

import 'ride_group.dart';

enum Concern { offRoute, stopped, separated, stale, pause }

typedef CrewPosition = ({RideMember member, Location point, int time});

bool currentSignal(RideMember member, int now) {
  final reported = member.reported;
  return reported != null &&
      reported <= now &&
      now - reported <= 900000 &&
      rideSignals.containsKey(member.signal);
}

class CrewNotice {
  final RideMember member;
  final Concern concern;
  final double value;
  const CrewNotice(this.member, this.concern, this.value);
  bool get urgent => concern != Concern.pause;
}

typedef Meeting = ({
  String name,
  Location point,
  bool finish,
  bool avoidHighways,
  bool avoidTolls,
});
typedef CrewReport = ({
  List<CrewNotice> notices,
  Meeting? meeting,
  bool marshal,
});

class CrewStage {
  final GuideRoute route;
  final Map<double, String> breaks;
  final String end;
  const CrewStage(this.route, this.breaks, this.end);

  factory CrewStage.read(String raw, List<int>? pauses, String end) {
    final track = jsonDecode(prepareReplay(raw)) as Map;
    final schedule = stageSchedule(track['schedule'], pauses);
    final route = GuideRoute.read(track);
    final breaks = <double, String>{};
    for (final s in schedule ?? []) {
      final at = (s['meters'] as num).toDouble();
      if (s['pause'] > 0 && at > 0 && at < route.length) {
        final name = (s['name'] as String).trim();
        breaks[at] = name.isEmpty ? 'Pause du roadbook' : name;
      }
    }
    return CrewStage(route, breaks, end);
  }

  Meeting next(double? progress) {
    // All clients target a fixed place in the roadbook, never a rider's fix.
    if (progress != null) {
      for (final stop in breaks.entries) {
        if (progress <= stop.key + 75) {
          return (
            name: stop.value,
            point: route.point(stop.key),
            finish: false,
            avoidHighways: route.avoidHighways,
            avoidTolls: route.avoidTolls,
          );
        }
      }
    }
    return (
      name: end,
      point: route.path.last,
      finish: true,
      avoidHighways: route.avoidHighways,
      avoidTolls: route.avoidTolls,
    );
  }
}

/// One fix and bounded evidence per pilot. Never persist coordinates or use
/// receipt time as a substitute for the time at which a sample was taken.
class _Pilot {
  final Location point;
  final int time;
  final Match? match;
  final int? still, outside;
  final Location anchor;
  int? apart;
  _Pilot(
    this.point,
    this.time,
    this.match,
    this.still,
    this.outside,
    this.anchor,
    this.apart,
  );

  bool fresh(int now) => now - time <= 20000;
  double? get onRoute => match != null && match!.gap <= 100 ? match!.at : null;

  static _Pilot update(
    _Pilot? last,
    GuideRoute? route,
    Location point,
    int time,
    double speed,
  ) {
    if (last != null && time - last.time > 16000) last = null;
    final distance = last?.point.distance(point);
    final course = last != null && distance! > 20
        ? last.point.heading(point)
        : null;
    var match = route?.nearest(
      point,
      near: last?.match?.at,
      course: course,
      window: math.max(350, (distance ?? 0) * 2 + 80),
    );
    if (match != null && last?.match != null && match.gap > 100) {
      match = route!.nearest(point, course: course);
    }
    final outside =
        match != null && match.gap > (last?.outside == null ? 120 : 80)
        ? last?.outside ?? time
        : null;
    final slow = speed >= 0 && speed < 1;
    final held =
        slow &&
        last != null &&
        last.still != null &&
        last.anchor.distance(point) <= 25;
    return _Pilot(
      point,
      time,
      match,
      slow ? (held ? last.still : time) : null,
      outside,
      held ? last.anchor : point,
      last?.apart,
    );
  }

  double gapTo(_Pilot other) {
    final a = onRoute, b = other.onRoute;
    final direct = point.distance(other.point);
    if (a == null || b == null || direct < 100) return direct;
    return (a - b).abs();
  }
}

class CrewTracker {
  final _pilots = <int, _Pilot>{};
  CrewStage? stage;

  void forget(int id) => _pilots.remove(id);
  void clear() => _pilots.clear();

  /// Older fixes can still establish a marshal's stale-position notice, but
  /// must never be shown as live riders on the navigation map.
  List<CrewPosition> positions(RideGroup group, int now) {
    final me = group.byId(group.self);
    if (!group.live || me == null) return const [];
    final scope = (group.byId(me.pilot) ?? me).ridingGroup;
    return List<CrewPosition>.unmodifiable([
      for (final entry in _pilots.entries)
        if (entry.key != me.id && entry.value.fresh(now))
          if (group.byId(entry.key) case final rider?)
            if (rider.pilot == null && rider.ridingGroup == scope)
              (member: rider, point: entry.value.point, time: entry.value.time),
    ]);
  }

  void accept(WebsocketReceivePosition p, int now) {
    final time = p.time.millisecondsSinceEpoch;
    final last = _pilots[p.userId];
    if (time > now + 3000 ||
        now - time > 20000 ||
        last != null && time <= last.time ||
        !(p.latitude.abs() <= 85 && p.longitude.abs() <= 180)) {
      return;
    }
    final point = Location(p.longitude, p.latitude);
    if (last != null &&
        time - last.time < 16000 &&
        point.distance(last.point) > (time - last.time) * .085 + 80) {
      return;
    }
    _pilots[p.userId] = _Pilot.update(last, stage?.route, point, time, p.speed);
  }

  CrewReport report(RideGroup group, int now) {
    final me = group.byId(group.self);
    if (!group.live || me == null) {
      clear();
      return (notices: const <CrewNotice>[], meeting: null, marshal: false);
    }
    final scope = (group.byId(me.pilot) ?? me).ridingGroup;
    final marshal =
        me.pilot == null &&
        (me.ridingDuty == 'lead' || me.ridingDuty == 'sweep');
    _pilots.removeWhere((id, p) {
      final rider = group.byId(id);
      return rider == null ||
          rider.pilot != null ||
          rider.ridingGroup != scope ||
          now - p.time > 300000;
    });
    final notices = <CrewNotice>[];
    final fresh = _pilots.values.where((p) => p.fresh(now)).toList();
    double? progress;
    for (final p in fresh) {
      final at = p.onRoute;
      if (at != null && (progress == null || at > progress)) progress = at;
    }
    for (final entry in _pilots.entries) {
      final rider = group.byId(entry.key)!;
      final p = entry.value;
      if (!p.fresh(now)) {
        p.apart = null;
        if (marshal &&
            rider.id != me.id &&
            now - p.time > sharedPositionLifetimeMs) {
          notices.add(CrewNotice(rider, Concern.stale, (now - p.time) / 1000));
        }
        continue;
      }
      if (!marshal || rider.id == me.id) {
        p.apart = null;
        continue;
      }
      // Distance to the nearest other pilot, not to an arbitrary leader.
      // Both pilots must still be sending; a timer alone cannot prove a gap.
      var separation = double.infinity;
      for (final peer in fresh) {
        if (p == peer) continue;
        separation = math.min(separation, p.gapTo(peer));
      }
      if (separation.isFinite && separation > (p.apart == null ? 1500 : 1100)) {
        p.apart ??= p.time;
      } else {
        p.apart = null;
      }
      if (p.outside != null && p.time - p.outside! >= 15000) {
        notices.add(CrewNotice(rider, Concern.offRoute, p.match!.gap));
      } else if (rider.signal == 'pause' &&
          currentSignal(rider, now) &&
          p.still != null &&
          p.still! <= rider.reported! + 20000) {
        notices.add(
          CrewNotice(rider, Concern.pause, (now - rider.reported!) / 1000),
        );
      } else if (p.still != null && p.time - p.still! >= 120000) {
        notices.add(
          CrewNotice(rider, Concern.stopped, (p.time - p.still!) / 1000),
        );
      } else if (p.apart != null && p.time - p.apart! >= 20000) {
        notices.add(CrewNotice(rider, Concern.separated, separation));
      }
    }
    notices.sort((a, b) {
      final priority = a.concern.index.compareTo(b.concern.index);
      return priority != 0 ? priority : a.member.id.compareTo(b.member.id);
    });
    return (
      notices: List<CrewNotice>.unmodifiable(notices),
      meeting: stage?.next(progress),
      marshal: marshal,
    );
  }
}
