import '../types/event_status_state.dart';
import '../types/minimal_event.dart';

enum HomePhase {
  discover,
  waiting,
  offered,
  prepare,
  today,
  ride,
  memories,
  explore,
}

/// The promoted row moves above the calendar without duplicating its event.
class HomePlan {
  final HomePhase phase;
  final MinimalEvent? event;
  const HomePlan(this.phase, this.event);

  static DateTime endOf(MinimalEvent e) =>
      e.endDate ?? e.startDate.add(const Duration(hours: 4));

  static bool _active(MinimalEvent e, DateTime now) =>
      (e.status == EventStatusState.scheduled ||
          e.status == EventStatusState.now) &&
      !e.startDate.isAfter(now) &&
      endOf(e).isAfter(now);

  static bool _future(MinimalEvent e, DateTime now) =>
      e.status == EventStatusState.scheduled && e.startDate.isAfter(now);

  static DateTime? offerEnd(MinimalEvent event) {
    if (event.registration != EventRegistration.offered ||
        event.offerDeadline == null) {
      return null;
    }
    final deadline = DateTime.fromMillisecondsSinceEpoch(event.offerDeadline!);
    return deadline.isBefore(event.startDate) ? deadline : event.startDate;
  }

  static bool _requested(MinimalEvent event) =>
      event.registration == EventRegistration.waiting ||
      event.registration == EventRegistration.offered;

  static HomePlan? discover(List<MinimalEvent> events, DateTime now) {
    // Older servers only expose requests in the club list.
    final requests = personal(events.where(_requested).toList(), now);
    if (requests.event != null) return requests;
    MinimalEvent? next;
    for (final event in events) {
      if (!_requested(event) &&
          _future(event, now) &&
          (next == null || event.startDate.isBefore(next.startDate))) {
        next = event;
      }
    }
    return next == null ? null : HomePlan(HomePhase.discover, next);
  }

  static HomePlan personal(
    List<MinimalEvent> events,
    DateTime now, {
    int? tracking,
  }) {
    MinimalEvent? live, next, recent, waiting, offered;
    for (final event in events) {
      // Requests are not memberships, even once the departure time passes.
      if (_requested(event)) {
        if (!_future(event, now)) continue;
        if (event.registration == EventRegistration.offered) {
          final end = offerEnd(event);
          if (end != null &&
              end.isAfter(now) &&
              (offered == null || end.isBefore(offerEnd(offered)!))) {
            offered = event;
          }
        } else if (waiting == null ||
            event.startDate.isBefore(waiting.startDate)) {
          waiting = event;
        }
        continue;
      }
      if (event.id == tracking &&
          (event.status == EventStatusState.now ||
              (event.status == EventStatusState.scheduled &&
                  !event.startDate.isAfter(now)))) {
        return HomePlan(HomePhase.ride, event);
      }
      if (_active(event, now)) {
        if (live == null || event.startDate.isAfter(live.startDate)) {
          live = event;
        }
      } else if (_future(event, now)) {
        if (next == null || event.startDate.isBefore(next.startDate)) {
          next = event;
        }
      } else if (event.status == EventStatusState.finished ||
          ((event.status == EventStatusState.now ||
                  event.status == EventStatusState.scheduled) &&
              !endOf(event).isAfter(now))) {
        if (event.startDate.isAfter(now)) continue;
        if (recent == null || _finished(event).isAfter(_finished(recent))) {
          recent = event;
        }
      }
    }
    if (live != null) return HomePlan(HomePhase.ride, live);
    if (offered != null) return HomePlan(HomePhase.offered, offered);
    if (next != null) {
      final day = next.startDate.toLocal();
      final local = now.toLocal();
      if (day.year == local.year &&
          day.month == local.month &&
          day.day == local.day) {
        return HomePlan(HomePhase.today, next);
      }
    }
    // Give the ride home a day in the spotlight, unless departure is imminent.
    if (recent != null) {
      final age = now.difference(_finished(recent));
      if ((age < const Duration(days: 1) &&
              (next == null ||
                  next.startDate.difference(now) >= const Duration(days: 1))) ||
          (next == null && age < const Duration(days: 7))) {
        return HomePlan(HomePhase.memories, recent);
      }
    }
    if (waiting != null &&
        (next == null || waiting.startDate.isBefore(next.startDate))) {
      return HomePlan(HomePhase.waiting, waiting);
    }
    return next == null
        ? const HomePlan(HomePhase.explore, null)
        : HomePlan(HomePhase.prepare, next);
  }

  static DateTime _finished(MinimalEvent e) {
    // When manually finished early, the planned end can still be in the future.
    final end = endOf(e);
    if (e.status == EventStatusState.finished &&
        e.updatedAt.isAfter(e.startDate) &&
        e.updatedAt.isBefore(end)) {
      return e.updatedAt;
    }
    return end;
  }

  String countdown(DateTime now) {
    final offer = phase == HomePhase.offered ? offerEnd(event!) : null;
    final until = (offer ?? event!.startDate).difference(now);
    final minutes = (until.inMilliseconds / 60000).ceil();
    if (offer != null && minutes <= 0) return 'Offre expirée';
    if (offer == null && minutes <= 1) return 'Départ imminent';
    final prefix = offer == null ? 'Dans' : 'Encore';
    if (minutes < 60) return '$prefix $minutes min';
    if (minutes < 1440) {
      final m = minutes % 60;
      return '$prefix ${minutes ~/ 60} h${m == 0 ? '' : ' ${m.toString().padLeft(2, '0')}'}';
    }
    final h = minutes ~/ 60 % 24;
    return '$prefix ${minutes ~/ 1440} j${h == 0 ? '' : ' $h h'}';
  }
}
