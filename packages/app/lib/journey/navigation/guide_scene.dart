import 'dart:math' as math;

import 'package:hollybike/event/group/crew_tracker.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:material_ui/material_ui.dart' show Icons, IconData;

import 'guide_conditions.dart';
import 'guide_fuel.dart';
import 'guide_pin.dart';
import 'guide_route.dart';
import 'guide_session.dart';

String guideDistance(double meters) {
  if (meters >= 1000) {
    return '${(meters / 1000).toStringAsFixed(meters >= 10000 ? 0 : 1).replaceFirst('.', ',')} km';
  }
  if (meters < 10) return '< 10 m';
  return '${(meters / 10).round() * 10} m';
}

String guideClock(int ms) {
  final date = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

class GuideAlert {
  final String id, title, detail;
  final IconData icon;
  final bool urgent;
  final double? distance;
  final String? speech;
  const GuideAlert(
    this.id,
    this.title,
    this.detail,
    this.icon, {
    this.urgent = false,
    this.distance,
    this.speech,
  });
}

String _initials(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .take(2)
    .map((word) => String.fromCharCode(word.runes.first))
    .join()
    .toUpperCase();

/// A frame belongs to the current GPS fix. Never carry an old rider position
/// or a notice on a previous route into the next frame.
class GuideScene {
  final List<GuidePin> pins;
  final List<GuideAlert> alerts;
  final List<CrewPosition> riders;
  final List<RideMember> signals;
  final List<GuideHazard> hazards;
  final GuideWeather? weather;
  final GuideStop? stop;
  final double? range, beforeReserve;
  final int? eta;
  final bool hasCrew, connected, trafficAvailable, weatherEnabled, loading;
  final int? loadedAt;

  const GuideScene({
    this.pins = const [],
    this.alerts = const [],
    this.riders = const [],
    this.signals = const [],
    this.hazards = const [],
    this.weather,
    this.stop,
    this.range,
    this.beforeReserve,
    this.eta,
    this.loadedAt,
    this.hasCrew = false,
    this.connected = false,
    this.trafficAvailable = false,
    this.weatherEnabled = false,
    this.loading = false,
  });

  factory GuideScene.read(
    GuideSession session,
    int now, {
    CrewWatch? crew,
    GuideConditions? conditions,
    GuideFuel? fuel,
    bool weatherEnabled = false,
    bool loading = false,
    bool gpsLost = false,
  }) {
    final valid = !gpsLost && session.fresh(now) && !session.checkingDirection;
    final onRoute = valid && !session.off && !session.arrived;
    final connected = crew != null && crew.available && crew.connected;
    final riders = connected ? crew.positions.toList() : <CrewPosition>[];
    final signals = crew?.available == true ? crew!.signals : <RideMember>[];
    final alerts = <GuideAlert>[];
    final pins = <GuidePin>[];
    final help = <int>{};
    for (final m in signals.where((m) => m.needsHelp)) {
      help.add(m.id);
      final fuel = m.signal == 'fuel';
      final message = fuel ? 'Besoin d’essence' : 'Problème mécanique';
      alerts.add(
        GuideAlert(
          'signal-${m.id}-${m.reported}',
          message,
          m.name,
          fuel ? Icons.local_gas_station_rounded : Icons.build_rounded,
          urgent: true,
          speech: 'Groupe. $message signalé.',
        ),
      );
    }
    if (connected) {
      for (final n in crew.report?.notices ?? const <CrewNotice>[]) {
        if (!n.urgent || help.contains(n.member.id)) continue;
        final label = switch (n.concern) {
          Concern.offRoute => 'Pilote hors tracé',
          Concern.stopped => 'Arrêt à vérifier',
          Concern.separated => 'Pilote isolé',
          Concern.stale => 'Position ancienne',
          Concern.pause => 'Pause confirmée',
        };
        alerts.add(
          GuideAlert(
            'crew-${n.member.id}-${n.concern}',
            label,
            n.member.name,
            Icons.groups_rounded,
            urgent: true,
            speech: 'Groupe. $label.',
          ),
        );
      }
    }

    final current = conditions?.isCurrent(session, now) == true
        ? conditions
        : null;
    final hazards = onRoute
        ? current?.ahead(session, now, includeWeather: weatherEnabled) ??
              const <GuideHazard>[]
        : const <GuideHazard>[];
    final road = <GuideAlert>[];
    final localWeather = <GuideAlert>[];
    for (final h in hazards) {
      if (h.distance >
          (h.blocking
              ? 10000
              : h.serious
              ? 5000
              : 2000)) {
        continue;
      }
      final urgent = h.serious || h.blocking || h.distance <= 500;
      (h.weather && h.distance < 30 ? localWeather : road).add(
        GuideAlert(
          h.id,
          h.shortTitle,
          h.place.isEmpty
              ? (h.weather ? 'Prévision météo' : 'À proximité du tracé')
              : h.place,
          h.weather
              ? Icons.thunderstorm_rounded
              : h.blocking
              ? Icons.block_rounded
              : Icons.warning_amber_rounded,
          urgent: urgent,
          distance: h.distance,
          speech: h.distance <= (h.blocking ? 3000 : 1200) ? h.title : null,
        ),
      );
      if (pins.length < 6 && h.distance >= 30) {
        pins.add(
          GuidePin(
            point: h.point,
            kind: h.weather ? 'weather' : 'traffic',
            label: h.shortTitle,
          ),
        );
      }
    }
    // A close hazard takes precedence over a remote restriction. Keep the
    // other signals in the stop-only panel instead of cycling while riding.
    road.sort((a, b) {
      int rank(GuideAlert h) => h.distance! <= 500
          ? 0
          : h.urgent
          ? 1
          : 2;
      return rank(a) != rank(b)
          ? rank(a).compareTo(rank(b))
          : a.distance!.compareTo(b.distance!);
    });
    if (road.isNotEmpty && road.first.distance! <= 500) {
      alerts.insert(0, road.removeAt(0));
    }
    GuideAlert? reserve;
    double? range, beforeReserve;
    if (onRoute &&
        session.connector == null &&
        fuel != null &&
        fuel.valid(now)) {
      range = fuel.remaining(session.at);
      beforeReserve = fuel.usable(session.at);
      if (beforeReserve <= 10000 && beforeReserve < session.remaining) {
        final low = beforeReserve <= 0;
        final label = low ? 'Réserve estimée atteinte' : 'Réserve en approche';
        reserve = GuideAlert(
          'fuel-$low',
          label,
          'Autonomie estimée · ${guideDistance(range)}',
          Icons.local_gas_station_rounded,
          distance: low ? null : beforeReserve,
          urgent: low,
          speech: label,
        );
      }
    }
    alerts.addAll(road.where((a) => a.distance! <= 1200));
    if (reserve != null && reserve.urgent) alerts.add(reserve);
    alerts.addAll(localWeather);
    alerts.addAll(road.where((a) => a.distance! > 1200));
    if (reserve != null && !reserve.urgent) alerts.add(reserve);

    final route = session.original;
    final at = session.connector == null ? session.at : session.returnAt;
    final stop = onRoute && session.connector == null
        ? session.upcomingStops.firstOrNull
        : null;
    if (stop != null) {
      final distance = stop.at - session.at;
      final station = stop.kind == 'fuel';
      final label = station
          ? 'Station prévue'
          : stop.pause > 0
          ? 'Pause · ${stop.pause} min'
          : 'Étape';
      alerts.add(
        GuideAlert(
          'stop-${stop.at}',
          label,
          stop.label,
          station ? Icons.local_gas_station_rounded : Icons.local_cafe_rounded,
          distance: distance,
          speech: distance <= 600 ? label : null,
        ),
      );
      pins.add(GuidePin(point: route.point(stop.at), label: '', kind: 'stop'));
    }
    int? eta;
    if (onRoute) {
      final seconds =
          guideSeconds(route, at, route.length) +
          (session.connector == null
              ? 0
              : guideSeconds(
                  session.current,
                  session.at,
                  session.current.length,
                ));
      eta = now + seconds * 1000;
    }

    if (valid) {
      final here = session.fix!.point;
      riders.sort(
        (a, b) => here.distance(a.point).compareTo(here.distance(b.point)),
      );
      for (final rider in riders.take(24)) {
        final m = rider.member;
        pins.add(
          GuidePin(
            point: rider.point,
            label: _initials(m.name),
            kind: help.contains(m.id) ? 'help' : m.duty,
          ),
        );
      }
    }
    return GuideScene(
      riders: riders,
      signals: signals,
      pins: pins,
      alerts: alerts,
      hasCrew: crew != null,
      connected: connected,
      hazards: hazards,
      weather: weatherEnabled && onRoute
          ? current?.weatherAt(session, now)
          : null,
      trafficAvailable: onRoute && current?.trafficAt(now) == true,
      loadedAt: current?.loadedAt,
      weatherEnabled: weatherEnabled,
      loading: loading,
      stop: stop,
      range: range,
      beforeReserve: beforeReserve,
      eta: eta,
    );
  }
}

/// Speech uses QUEUE_FLUSH on Android. Never interrupt a turn with secondary
/// information, or repeat the same notice at every GPS sample.
class GuideAnnouncements {
  final _spoken = <String, int>{};
  int _quietUntil = 0;

  String? next(GuideSession session, GuideScene scene, int now) {
    if (!session.fresh(now)) return null;
    final maneuver = session.announcement();
    if (maneuver != null) {
      _quietUntil = now + 6500;
      return maneuver;
    }
    if (now < _quietUntil ||
        session.off ||
        session.arrived ||
        session.checkingDirection) {
      return null;
    }
    final speed = session.fix!.speed;
    if (session.until <= math.max(80, speed.isFinite ? speed * 7 : 0)) {
      return null;
    }
    _spoken.removeWhere((_, expiry) => expiry <= now);
    final alert = scene.alerts
        .where((a) => a.speech != null && !_spoken.containsKey(a.id))
        .firstOrNull;
    if (alert == null) {
      return null;
    }
    _spoken[alert.id] = now + 15 * 60000;
    _quietUntil = now + 8000;
    final distance = alert.distance;
    if (distance == null || distance < 50) return alert.speech;
    return 'Dans ${(distance / 50).round() * 50} mètres. ${alert.speech}';
  }
}
