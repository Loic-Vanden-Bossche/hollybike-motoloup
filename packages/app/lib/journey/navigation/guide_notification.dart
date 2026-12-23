import 'dart:math' as math;

import 'guide_route.dart';
import 'guide_scene.dart';
import 'guide_session.dart';

/// One stream of Android updates per active ride. A GPS sample, a timer and a
/// crew refresh may arrive together. Only visible changes cross the bridge.
class GuideNotificationFrames {
  int? _sent;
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
  }) {
    final fresh = issue == null && session.fresh(now);
    final done = session.arrived;
    final guiding =
        fresh && !session.checkingDirection && !session.off && !done;
    final cue = guiding ? session.next : null;
    final alert = guiding ? scene.alerts.firstOrNull : null;
    final urgent = alert?.urgent == true;
    final event = (
      session,
      cue,
      done,
      fresh,
      issue,
      session.checkingDirection,
      session.wrongWay,
      session.off,
      session.deviated,
      session.pending != null,
      session.failed,
      alert?.id,
      urgent,
      voice,
      discreet,
      audioIssue,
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
      if (elapsed < interval) return null;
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
    if (coalesce && _content == content) return null;
    _sent = now;
    _event = event;
    _content = content;
    return {
      'title': title,
      'detail': detail,
      'summary': summary,
      'alert': notice,
      'direction': direction,
      'chip': chip,
      'progress': done
          ? 1000
          : (session.at / session.current.length * 1000).round().clamp(0, 999),
      'voice': voice,
      'audioIssue': ?audioIssue,
      'urgent': urgent || fresh && session.wrongWay,
      'private': discreet,
    };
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
        'puis ${following.label.toLowerCase()}',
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
