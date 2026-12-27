import 'package:hollybike/event/group/crew_tracker.dart';

import 'guide_audio.dart';
import 'guide_route.dart';
import 'guide_scene.dart';
import 'guide_session.dart';

/// Exists only while the host is projecting this ride. The geometry is sent
/// once per leg, independently of notification visibility and speech settings.
final class GuideAuto {
  GuideRoute? _route;
  int? _sent, _fix;
  Record? _live;

  Map<String, Object?>? read(
    GuideSession session,
    GuideScene scene,
    int now, {
    required bool map,
    required bool online,
    required bool fresh,
    required bool card,
  }) {
    final fix = fresh ? session.fix : null;
    final route = map ? session.current : null;
    final redraw = _route != route;
    final riders = map && scene.connected && fresh && !session.arrived
        ? scene.riders
        : const <CrewPosition>[];
    // CrewWatch has already filtered out old fixes, other paces and the
    // observer, using the server clock. Never compare rider and phone clocks.
    final signals = {for (final m in scene.signals) m.id: m.signal};
    final weather = scene.weather?.summary;
    final live = (
      fresh,
      scene.connected,
      scene.hasCrew,
      scene.weatherEnabled,
      weather,
      scene.trafficAvailable,
      scene.loadedAt,
      scene.loading,
      scene.stop,
      scene.range?.round(),
      scene.beforeReserve?.round(),
      Object.hashAll(
        riders.map((r) => (r.member.id, r.member.duty, r.point.x, r.point.y)),
      ),
      Object.hashAll(signals.entries.map((s) => (s.key, s.value))),
      Object.hashAll(scene.alerts.map((a) => (a.id, a.title, a.urgent))),
      Object.hashAll(scene.hazards.map((h) => h.id)),
    );
    final elapsed = now - (_sent ?? now);
    // Data can change on an unchanged local fix, e.g. a rider moves or the
    // weather request finishes. Only throttle redundant local GPS samples.
    if (!card &&
        !redraw &&
        live == _live &&
        (fix?.time == _fix || elapsed >= 0 && elapsed < 850)) {
      return null;
    }
    _live = live;
    _fix = fix?.time;
    _sent = now;
    _route = route;
    final followingRoute =
        fresh &&
        !session.approachingStart &&
        !session.checkingDirection &&
        !session.off &&
        !session.arrived;
    final cue = followingRoute ? session.next : null;
    final next = followingRoute ? session.following : null;
    final camera = map && fix != null ? session.camera(valid: true) : null;
    final speed = fix?.speed;
    return {
      'private': !map,
      'online': map && online,
      if (redraw && route != null) 'route': _geometry(route.path),
      if (fix != null) 'fixTime': fix.time,
      if (camera != null) ...{
        // During the approach, the phone centres the camera on the start.
        // Keep the rider arrow at the actual GPS position in that case.
        'position': (camera.approach ?? camera.center).coordinates,
        if (camera.heading.isFinite) 'bearing': camera.heading % 360,
      },
      if (speed != null && speed >= 0 && speed <= 100) 'speed': speed,
      if (map) ...{
        'markers': _markers(riders, signals, fix?.point),
        'live': _summary(session, scene, weather, riders, followingRoute),
      },
      // The host treats 1.0 as arrival. A GPS fix can project onto the last
      // point while still being outside the session's arrival radius.
      if (followingRoute || session.arrived)
        'progress': session.arrived
            ? 1.0
            : (session.at / session.current.length).clamp(0.0, 0.999999),
      if (cue != null) ...{
        'turn': cue.label,
        'turnMeters': session.until,
        'remainingMeters': session.remaining,
        if (scene.eta case final int eta when eta >= now)
          'remainingSeconds': (eta - now) ~/ 1000,
        if (map && cue.road.isNotEmpty && cue.road.length <= 80)
          'road': cue.road,
        if (next != null) ...{
          'nextTurn': next.label,
          'nextDirection': next.direction.name,
          'nextMeters': next.at - cue.at,
        },
      },
    };
  }

  // The host gets anonymous positions and a role glyph. It never needs a
  // rider identifier, name, initials, websocket timestamp or roster payload.
  static List<List<Object>> _markers(
    List<CrewPosition> riders,
    Map<int, String?> signals,
    Location? here,
  ) {
    if (riders.isEmpty || here == null) return const [];
    final selected = <({Location point, String role, int rank, double gap})>[];
    for (final rider in riders) {
      final point = rider.point;
      if (!(point.x.abs() <= 180 && point.y.abs() <= 85)) continue;
      final (role, rank) = switch (signals[rider.member.id]) {
        'fuel' || 'mechanical' => ('help', 0),
        'meet' => ('meet', 1),
        'pause' => ('pause', 1),
        _ => switch (rider.member.duty) {
          'lead' => ('lead', 1),
          'sweep' => ('sweep', 1),
          _ => ('rider', 2),
        },
      };
      selected.add((
        point: point,
        role: role,
        rank: rank,
        gap: here.distance(point),
      ));
    }
    selected.sort(
      (a, b) =>
          a.rank != b.rank ? a.rank.compareTo(b.rank) : a.gap.compareTo(b.gap),
    );
    return [
      for (final r in selected.take(16)) [r.point.x, r.point.y, r.role],
    ];
  }

  static Map<String, Object?> _summary(
    GuideSession session,
    GuideScene scene,
    String? weather,
    List<CrewPosition> riders,
    bool following,
  ) {
    final notices = <String>{};
    final pins = <List<Object>>[];
    // Use only the short title. An alert's detail can contain a person's name
    // and the internal ID may contain exact coordinates or account IDs.
    for (final alert in scene.alerts) {
      if (!following && alert.sound != GuideSound.group) continue;
      final distance = alert.distance;
      notices.add(
        distance == null
            ? alert.title
            : '${alert.title} · ${distance < 30 ? 'Ici' : guideDistance(distance)}',
      );
      if (notices.length == 5) break;
    }
    if (following) {
      for (final h in scene.hazards) {
        if (h.distance < 30 || h.weather && !scene.weatherEnabled) continue;
        pins.add([h.point.x, h.point.y, h.weather ? 'weather' : 'traffic']);
        if (pins.length == 6) break;
      }
    }
    String? next, fuel;
    if (following && session.connector == null) {
      for (final stop in session.upcomingStops) {
        final station = stop.kind == 'fuel';
        if (next != null && !station) continue;
        final point = session.itinerary.point(stop.at);
        pins.add([point.x, point.y, station ? 'fuel' : 'stop']);
        final label = '${stop.label} · ${guideDistance(stop.at - session.at)}';
        next ??= label;
        if (station) {
          fuel = label;
          break;
        }
      }
    }
    return {
      'crew': scene.hasCrew || scene.connected,
      'connected': scene.connected,
      'riders': riders.length,
      'lead': riders.any((r) => r.member.duty == 'lead'),
      'sweep': riders.any((r) => r.member.duty == 'sweep'),
      'help': scene.signals.where((m) => m.needsHelp).length,
      'trafficAvailable': following && scene.trafficAvailable,
      'traffic': following ? scene.hazards.where((h) => !h.weather).length : 0,
      'weatherEnabled': scene.weatherEnabled,
      if (following && scene.weatherEnabled) 'weather': ?weather,
      'loading': scene.loading,
      'alerts': notices.toList(),
      'pins': pins,
      if (following) ...{
        'range': ?scene.range,
        'beforeReserve': ?scene.beforeReserve,
        'stop': ?next,
        'fuelStop': ?fuel,
      },
    };
  }

  /// Keep both endpoints and the largest bend in each bucket. Linear in
  /// input size, bounded IPC even on a dense GPX, no invented track points.
  static List<List<double>> _geometry(List<Location> path) {
    const limit = 5000;
    if (path.length <= limit) return [for (final p in path) p.coordinates];
    final stride = (path.length - 2) / (limit - 2);
    final result = [path.first.coordinates];
    var origin = path.first;
    for (var i = 0; i < limit - 2; i++) {
      final start = 1 + (i * stride).floor();
      final end = i == limit - 3
          ? path.length - 1
          : 1 + ((i + 1) * stride).floor();
      final dx = path[end].x - origin.x, dy = path[end].y - origin.y;
      var selected = path[start], largest = -1.0;
      for (var j = start; j < end; j++) {
        final point = path[j];
        final area = ((point.x - origin.x) * dy - (point.y - origin.y) * dx)
            .abs();
        if (area > largest) {
          largest = area;
          selected = point;
        }
      }
      result.add(selected.coordinates);
      origin = selected;
    }
    result.add(path.last.coordinates);
    return result;
  }
}
