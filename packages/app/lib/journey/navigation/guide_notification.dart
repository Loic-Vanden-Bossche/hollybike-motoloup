import 'dart:math' as math;

import 'package:hollybike/positions/background/ride_points.dart';

import 'guide_audio.dart';
import 'guide_auto.dart';
import 'guide_route.dart';
import 'guide_scene.dart';
import 'guide_session.dart';

/// One stream of Android updates per active ride. A GPS sample, a timer and a
/// crew refresh may arrive together. Only visible changes cross the bridge.
class GuideNotificationFrames {
  int? _sent;
  GuideRoute? _route;
  int _revision = 0;
  bool? _private;
  GuideAuto? _auto;

  void project(bool enabled) {
    if (enabled) {
      _auto ??= GuideAuto();
    } else {
      _auto = null;
    }
  }

  // Sample by distance, not by density of GPX points.
  List<List<double>> _preview(GuideRoute route) {
    final count = (route.path.length - 1).clamp(1, 127);
    return [
      for (var i = 0; i <= count; i++)
        route.point(route.length * i / count).coordinates,
    ];
  }

  Record? _event, _content;

  Map<String, Object?>? next(
    GuideSession session,
    GuideScene scene,
    int now, {
    required bool voice,
    required bool discreet,
    String? issue,
    String? audioIssue,
    bool force = false,
    bool autoMap = true,
    bool online = false,
    void Function(Map<String, Object?>)? onMapOnly,
  }) {
    final fresh = issue == null && session.fresh(now);
    final auto = _auto;
    // Projection-only GPS updates never invalidate the Android notification.
    Map<String, Object?>? projectFrame(bool card) => auto?.read(
      session,
      scene,
      now,
      map: autoMap,
      online: online,
      fresh: fresh,
      card: card,
    );

    void updateMap() {
      if (onMapOnly != null && auto != null) {
        final data = projectFrame(false);
        if (data != null) onMapOnly(data);
      }
    }

    final done = session.arrived;
    final gps = !fresh
        ? (issue == null && session.awaitingFix ? 'searching' : 'lost')
        : session.uncertainGps
        ? 'weak'
        : 'ok';
    final guiding =
        fresh && !session.checkingDirection && !session.off && !done;
    final cue = guiding ? session.next : null;
    // A rider's explicit distress signal does not depend on our GPS. Only
    // retain anonymous group signals without a distance when the fix fails.
    final alert = done
        ? null
        : guiding
        ? scene.alerts.firstOrNull
        : scene.alerts
              .where(
                (a) =>
                    a.urgent &&
                    a.sound == GuideSound.group &&
                    a.distance == null,
              )
              .firstOrNull;
    final urgent = alert?.urgent == true;
    final canEnd =
        fresh &&
        !session.moving &&
        session.fix!.speed >= 0 &&
        !session.uncertainGps;
    final event = (
      canEnd,
      session.current,
      session,
      cue,
      done,
      fresh,
      gps,
      issue,
      session.checkingDirection,
      session.wrongWay,
      session.off,
      session.approachingStart,
      session.deviated,
      session.pending != null,
      session.failed,
      alert?.id,
      urgent,
      voice,
      discreet,
      audioIssue,
      auto,
      auto != null && autoMap,
      auto != null && autoMap && online,
    );
    final elapsed = now - (_sent ?? now);
    // Send a new maneuver, alert or GPS state immediately. Leave unchanged
    // counters alone, with a heartbeat for the Android service every 30 s.
    final coalesce =
        !force && _event == event && elapsed >= 0 && elapsed < 30000;
    if (coalesce) {
      final speed = session.fix?.speed ?? 0;
      final close = math.max(180, speed.isFinite ? speed * 9 : 0);
      final distance = math.min(
        guiding ? session.until : double.infinity,
        alert?.distance ?? double.infinity,
      );
      final interval = distance <= close
          ? 1000
          : distance <= 800
          ? 2000
          : 5000;
      if (elapsed < interval) {
        updateMap();
        return null;
      }
    }

    final String title, detail, direction, chip;
    if (done) {
      title = 'Vous êtes arrivé';
      detail = 'Fin du guidage';
      direction = Direction.finish.name;
      chip = 'Arrivé';
    } else if (!fresh || session.checkingDirection) {
      title =
          issue ??
          (fresh
              ? 'Vérification du cap'
              : session.awaitingFix
              ? 'Recherche du GPS'
              : 'Signal GPS perdu');
      detail = 'Consignes en attente';
      direction = 'gps';
      chip = fresh ? 'Cap' : 'GPS';
    } else if (session.approachingStart) {
      title = 'Rejoindre le départ';
      chip = '${session.startDistance.round()} m';
      detail = '$chip à vol d’oiseau';
      direction = 'gps';
    } else if (session.off) {
      final pending = session.pending != null;
      title = session.wrongWay
          ? 'Sens opposé'
          : pending
          ? 'Calcul de la liaison'
          : session.deviated
          ? 'Hors du tracé'
          : 'Écart détecté';
      detail = session.failed
          ? 'Liaison indisponible'
          : session.wrongWay
          ? (pending ? 'Calcul de la liaison' : 'Vérifiez le sens du parcours')
          : 'À ${guideDistance(session.gap)} du tracé';
      direction = session.wrongWay ? 'wrong' : 'off';
      chip = session.wrongWay ? 'Cap' : 'Écart';
    } else {
      chip = guideDistance(session.until);
      title = '$chip · ${cue!.label}';
      detail = _detail(session, cue, discreet);
      direction = cue.direction.name;
    }

    final summary = guiding ? _summary(session, scene, discreet) : '';
    final notice = _notice(alert);
    final content = (title, detail, summary, notice);
    if (coalesce && _content == content) {
      updateMap();
      return null;
    }
    _sent = now;
    _event = event;
    _content = content;
    final redraw = _route != session.current || _private != discreet;
    if (redraw) {
      _route = session.current;
      _private = discreet;
      _revision++;
    }
    return {
      'version': 1,
      'routeRevision': _revision,
      'auto': ?projectFrame(true),
      'canEnd': canEnd,
      'gps': gps,
      'pending': session.pending != null,
      if (guiding) 'turnMeters': session.until,
      if (guiding) 'remainingMeters': session.remaining,
      if (guiding && scene.eta != null) 'etaEpochMs': scene.eta,
      if (redraw && !discreet) 'preview': ridePoints(_preview(session.current)),
      'title': title,
      'detail': detail,
      'summary': summary,
      'alert': notice,
      'direction': direction,
      'chip': chip,
      if (guiding || done)
        'progress': done
            ? 1000
            : (session.at / session.current.length * 1000).round().clamp(
                0,
                999,
              ),
      if (guiding && session.connector != null) 'link': true,
      if (guiding && !discreet && session.connector == null)
        'stops': _milestones(session),
      'voice': voice,
      'audioIssue': ?audioIssue,
      'urgent':
          urgent ||
          !done &&
              (fresh && session.wrongWay ||
                  issue != null ||
                  !fresh && !session.awaitingFix),
      'private': discreet,
    };
  }

  // Only percentages cross the platform bridge. Keep nearby roadbook
  // entries from turning into an unreadable cluster on a short progress bar.
  List<int> _milestones(GuideSession session) {
    final marks = <int>[];
    final length = session.current.length;
    for (final stop in session.upcomingStops) {
      final position = (stop.at / length * 1000).round();
      if (position >= 990 ||
          position <= 0 ||
          marks.isNotEmpty && position - marks.last < 36) {
        continue;
      }
      marks.add(position);
      if (marks.length == 5) break;
    }
    return marks;
  }

  // Only this line may carry a street name. The lock-screen title and chip
  // are always constructed from the direction and the rounded distance.
  String _detail(GuideSession session, Maneuver cue, bool discreet) {
    final following = session.following;
    final link = session.connector != null;
    return [
      if (link) 'Liaison',
      if (!discreet && cue.road.isNotEmpty)
        cue.road
      else if (cue.estimated)
        'D’après le tracé GPS'
      else if (!link)
        'Sur le parcours',
      if (session.until < 500 &&
          following != null &&
          following.at - cue.at < 180)
        'puis ${following.label.toLowerCase()} après ${guideDistance(following.at - cue.at)}',
    ].join(' · ');
  }

  String _summary(GuideSession session, GuideScene scene, bool discreet) {
    final count = scene.riders.length;
    final weather = scene.weather;
    return [
      guideDistance(session.remaining),
      if (scene.eta != null) 'Arrivée ${guideClock(scene.eta!)}',
      if (!discreet && scene.hasCrew)
        scene.connected
            ? '$count pilote${count > 1 ? 's' : ''}'
            : 'Groupe hors ligne',
      if (weather != null)
        weather.temperature == null
            ? weather.summary
            : '${weather.temperature!.round()} °C',
      if (scene.trafficAvailable)
        'Trafic · ${scene.hazards.where((h) => !h.weather).length}',
    ].join(' · ');
  }

  // GuideAlert.detail may contain a rider's name or a private stop address.
  // Its identifier can contain coordinates. Never forward either to Android.
  String? _notice(GuideAlert? alert) {
    if (alert == null) return null;
    final distance = alert.distance;
    if (distance == null) return alert.title;
    return '${alert.title} · ${distance < 30 ? 'Ici' : guideDistance(distance)}';
  }
}
