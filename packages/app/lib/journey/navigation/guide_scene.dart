import 'dart:math' as math;

import 'package:hollybike/event/group/crew_tracker.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:material_ui/material_ui.dart'
    show Icons, IconData, StringCharacters;

import 'guide_audio.dart';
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
  final GuideSound sound;
  final ({double at, Location point})? roadPass;
  const GuideAlert(
    this.id,
    this.title,
    this.detail,
    this.icon, {
    this.urgent = false,
    this.distance,
    this.speech,
    this.sound = GuideSound.danger,
    this.roadPass,
  });
}

String _initials(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .take(2)
    .map((word) => word.characters.first)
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

  /// Both renderers use the nearest rider as the anchor of a group. Keep
  /// special duties and requests for help individually identifiable.
  List<GuidePin> movingPins(double radius, {String? banner}) {
    final result = <GuidePin>[];
    final counts = <int, int>{};
    for (final pin in pins) {
      if (pin.kind == 'rider') {
        final index = result.indexWhere(
          (other) =>
              other.kind == 'rider' && other.point.distance(pin.point) < radius,
        );
        if (index >= 0) {
          counts[index] = (counts[index] ?? 1) + 1;
          continue;
        }
      }
      final repeated =
          pin.label == banner &&
          (pin.kind == 'traffic' || pin.kind == 'weather');
      result.add(
        repeated ? GuidePin(point: pin.point, kind: pin.kind, label: '') : pin,
      );
    }
    for (final MapEntry(key: index, value: count) in counts.entries) {
      result[index] = GuidePin(
        point: result[index].point,
        kind: 'rider',
        label: '$count',
      );
    }
    return result;
  }

  factory GuideScene.read(
    GuideSession session,
    int now, {
    CrewWatch? crew,
    GuideConditions? conditions,
    GuideFuel? fuel,
    bool weatherEnabled = false,
    bool loading = false,
    bool gpsLost = false,
    bool includePins = true,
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
          sound: GuideSound.group,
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
            sound: GuideSound.group,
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
          sound: h.weather
              ? GuideSound.weather
              : h.serious
              ? GuideSound.danger
              : GuideSound.traffic,
          roadPass: h.weather
              ? null
              : (at: session.at + h.distance, point: h.point),
        ),
      );
      if (includePins && pins.length < 6 && h.distance >= 30) {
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
      range = fuel.remaining(session.fuelDistance);
      beforeReserve = fuel.usable(session.fuelDistance);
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
          sound: GuideSound.fuel,
        );
      }
    }
    alerts.addAll(road.where((a) => a.distance! <= 1200));
    if (reserve != null && reserve.urgent) alerts.add(reserve);
    alerts.addAll(localWeather);

    final route = session.itinerary;
    final at = session.connector == null ? session.at : session.returnAt;
    final stop = onRoute && session.connector == null
        ? session.upcomingStops.firstOrNull
        : null;
    GuideAlert? landmark;
    if (stop != null) {
      final distance = stop.at - session.at;
      final station = stop.kind == 'fuel';
      final label = station
          ? 'Station prévue'
          : stop.pause > 0
          ? 'Pause · ${stop.pause} min'
          : 'Étape';
      landmark = GuideAlert(
        'stop-${stop.at}',
        label,
        stop.label,
        station ? Icons.local_gas_station_rounded : Icons.local_cafe_rounded,
        distance: distance,
        speech: distance <= 600 ? label : null,
        sound: station ? GuideSound.fuel : GuideSound.stop,
      );
      if (includePins) {
        pins.add(
          GuidePin(
            point: route.point(stop.at),
            label: '',
            kind: session.detour?.pump == stop.at ? 'fuel' : 'stop',
          ),
        );
      }
    }
    // A distant advisory should not mask an imminent planned stop.
    if (landmark != null && landmark.distance! <= 600) alerts.add(landmark);
    alerts.addAll(road.where((a) => a.distance! > 1200));
    if (reserve != null && !reserve.urgent) alerts.add(reserve);
    if (landmark != null && landmark.distance! > 600) alerts.add(landmark);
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
      eta = now + seconds * 1000 + session.pauseMillis;
    }

    if (includePins && valid) {
      final here = session.fix!.point;
      // Prioritize help before applying the map's bounded pin budget.
      riders.sort((a, b) {
        final aHelp = help.contains(a.member.id),
            bHelp = help.contains(b.member.id);
        if (aHelp != bHelp) return aHelp ? -1 : 1;
        return here.distance(a.point).compareTo(here.distance(b.point));
      });
      for (final rider in riders.take(24)) {
        final m = rider.member;
        pins.add(
          GuidePin(
            point: rider.point,
            label: _initials(m.name),
            kind: help.contains(m.id) ? 'help' : m.ridingDuty,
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
      trafficAvailable: onRoute && current?.trafficAt(now, session) == true,
      loadedAt: current?.trafficLoadedAt,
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
  static const _quietMs = 8000;
  static const _expiryMs = 15 * 60000;
  // At most one secondary alert every eight seconds for fifteen minutes.
  static const _limit = 128;
  final _spoken =
      <String, ({int expiry, ({double at, Location point})? pass})>{};
  int _quietUntil = 0;

  /// In-memory handoff between engines only. Hazard IDs and pass positions
  /// stay out of Android notifications, storage and logs. Absolute deadlines
  /// prevent repeated handoffs from extending the original silence.
  Map<String, Object?> checkpoint(int now) {
    final spoken = <List<Object>>[];
    for (final entry in _spoken.entries) {
      final notice = entry.value;
      if (notice.expiry <= now || entry.key.length > 256) continue;
      spoken.add([
        entry.key,
        notice.expiry,
        if (notice.pass case final pass?) ...[
          pass.at,
          pass.point.x,
          pass.point.y,
        ],
      ]);
      if (spoken.length == _limit) break;
    }
    return {
      if (_quietUntil > now) 'quietUntil': _quietUntil,
      if (spoken.isNotEmpty) 'spoken': spoken,
    };
  }

  void restore(Map data, int now) {
    _spoken.clear();
    final until = data['quietUntil'];
    _quietUntil = until is int && until > now && until <= now + _quietMs
        ? until
        : 0;
    final spoken = data['spoken'];
    if (spoken is! List) return;
    for (final row in spoken.take(_limit)) {
      if (row is! List || (row.length != 2 && row.length != 5)) continue;
      final id = row[0], expiry = row[1];
      if (id is! String ||
          id.length > 256 ||
          expiry is! int ||
          expiry <= now ||
          expiry > now + _expiryMs) {
        continue;
      }
      ({double at, Location point})? pass;
      if (row.length == 5) {
        final at = row[2];
        if (at is! num || !at.isFinite || at < 0) continue;
        try {
          pass = (at: at.toDouble(), point: Location.read(row.sublist(3)));
        } on FormatException {
          continue;
        }
      }
      _spoken[id] = (expiry: expiry, pass: pass);
    }
  }

  /// Always resolve against the active leg and latest fix. Replaying a cached
  /// phrase could direct the rider back to a turn already behind them.
  String? repeat(GuideSession session, int now) {
    if (!session.fresh(now)) return null;
    final message = session.announcement(
      repeatTurn: true,
      includeDistant: true,
    );
    if (message != null) _quietUntil = now + 6500;
    return message;
  }

  String? next(
    GuideSession session,
    GuideScene scene,
    int now, {
    bool repeatTurn = false,
    GuideOptions options = const GuideOptions(),
  }) {
    if (!session.fresh(now)) return null;
    final maneuver = session.announcement(
      repeatTurn: repeatTurn,
      alertsOnly: options.alertsOnly,
    );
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
    if (!options.alertsOnly &&
        session.until <= math.max(80, speed.isFinite ? speed * 7 : 0)) {
      return null;
    }
    _spoken.removeWhere((_, notice) => notice.expiry <= now);
    final alert = scene.alerts.where((a) {
      if (a.speech == null || !options.allows(a.sound)) return false;
      final previous = _spoken[a.id];
      if (previous == null) return true;
      // As in RoadStage.passes, distinguish a new pass over the same
      // hazard from GPS jitter and the other end of a long work zone.
      final last = previous.pass, next = a.roadPass;
      return last != null &&
          next != null &&
          next.at - last.at > 500 &&
          next.point.distance(last.point) <= 150;
    }).firstOrNull;
    if (alert == null) {
      return null;
    }
    _spoken[alert.id] = (expiry: now + _expiryMs, pass: alert.roadPass);
    _quietUntil = now + _quietMs;
    final distance = alert.distance;
    if (distance == null || distance < 50) return alert.speech;
    return 'Dans ${spokenDistance((distance / 50).round() * 50)}. ${alert.speech}';
  }
}
