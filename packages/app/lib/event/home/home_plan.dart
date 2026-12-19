import '../types/event_status_state.dart';
import '../types/minimal_event.dart';

enum HomePhase { discover, prepare, today, ride, memories, explore }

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

  static HomePlan? discover(List<MinimalEvent> events, DateTime now) {
    MinimalEvent? next;
    for (final event in events) {
      if (_future(event, now) &&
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
    MinimalEvent? live, next, recent;
    for (final event in events) {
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
    final until = event!.startDate.difference(now);
    final minutes = (until.inMilliseconds / 60000).ceil();
    if (minutes <= 1) return 'Départ imminent';
    if (minutes < 60) return 'Dans $minutes min';
    if (minutes < 1440) {
      final m = minutes % 60;
      return 'Dans ${minutes ~/ 60} h${m == 0 ? '' : ' ${m.toString().padLeft(2, '0')}'}';
    }
    final h = minutes ~/ 60 % 24;
    return 'Dans ${minutes ~/ 1440} j${h == 0 ? '' : ' $h h'}';
  }
}
