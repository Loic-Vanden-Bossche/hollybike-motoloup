import 'package:intl/intl.dart';
import 'package:hollybike/shared/types/json_map.dart';

import '../types/event.dart';
import '../types/event_details.dart';
import '../types/event_journey_step.dart';

String tripDate(DateTime date) =>
    DateFormat('yyyy-MM-dd', 'fr_FR').format(date.toLocal());
String tripClock(DateTime date) =>
    DateFormat('HH:mm', 'fr_FR').format(date.toLocal());
String tripLabel(String date) =>
    DateFormat('EEEE d MMMM', 'fr_FR').format(DateTime.parse(date));

bool multiDay(Event event) =>
    event.endDate != null &&
    tripDate(event.startDate) != tripDate(event.endDate!) &&
    event.endDate!.isAfter(event.startDate);

// Count calendar dates, not 24-hour intervals across a change of clocks.
DateTime _civil(DateTime date) {
  final t = date.toLocal();
  return DateTime.utc(t.year, t.month, t.day);
}

int dayCount(Event event) =>
    _civil(event.endDate ?? event.startDate)
        .difference(_civil(event.startDate))
        .inDays +
    1;

int? tripDayNumber(Event event, DateTime date) {
  final day = _civil(date).difference(_civil(event.startDate)).inDays + 1;
  return day >= 1 && day <= dayCount(event) ? day : null;
}

DateTime tripDateAt(Event event, int index) {
  final start = event.startDate.toLocal();
  return DateTime(start.year, start.month, start.day + index);
}

DateTime _time(int epoch) => DateTime.fromMillisecondsSinceEpoch(epoch);

class Booking {
  final String kind, name, note;
  final DateTime? at;
  final bool confirmed;
  const Booking(
    this.kind,
    this.name, {
    this.note = '',
    this.at,
    this.confirmed = false,
  });

  factory Booking.fromJson(JsonMap json) => Booking(
    json['kind'],
    json['name'],
    note: json['note'] ?? '',
    at: json['at'] == null ? null : _time(json['at']),
    confirmed: json['confirmed'] ?? false,
  );
  JsonMap toJson() => {
    'kind': kind,
    'name': name,
    'note': note,
    'at': at?.millisecondsSinceEpoch,
    'confirmed': confirmed,
  };
}

class Room {
  final String name;
  final List<String> guests;
  const Room(this.name, this.guests);
  factory Room.fromJson(JsonMap json) =>
      Room(json['name'], (json['guests'] as List).cast<String>());
  JsonMap toJson() => {'name': name, 'guests': guests};
}

class TripDay {
  final String date, title;
  final DateTime start, finish;
  final List<int> steps;
  final List<Booking> bookings;
  final List<Room> rooms;
  final int? budget;
  const TripDay({
    required this.date,
    required this.title,
    required this.start,
    required this.finish,
    this.steps = const [],
    this.bookings = const [],
    this.rooms = const [],
    this.budget,
  });

  factory TripDay.fromJson(JsonMap json) => TripDay(
    date: json['date'],
    title: json['title'],
    start: _time(json['start']),
    finish: _time(json['finish']),
    budget: json['budget'],
    steps: (json['steps'] as List? ?? []).cast<int>(),
    bookings: [for (final b in json['bookings'] ?? []) Booking.fromJson(b)],
    rooms: [for (final r in json['rooms'] ?? []) Room.fromJson(r)],
  );
  JsonMap toJson() => {
    'date': date,
    'title': title,
    'start': start.millisecondsSinceEpoch,
    'finish': finish.millisecondsSinceEpoch,
    'offset': start.toLocal().timeZoneOffset.inMinutes,
    'endOffset': finish.toLocal().timeZoneOffset.inMinutes,
    'budget': budget,
    'steps': steps,
    'bookings': bookings.map((b) => b.toJson()).toList(),
    'rooms': rooms.map((r) => r.toJson()).toList(),
  };

  String get hours => '${tripClock(start)} – ${tripClock(finish)}';
  bool within(Event event) =>
      !start.isBefore(event.startDate) &&
      event.endDate != null &&
      !finish.isAfter(event.endDate!);
  List<EventJourneyStep> routes(EventDetails details) => [
    for (final step in details.journeySteps)
      if (steps.contains(step.id)) step,
  ]..sort((a, b) => a.position.compareTo(b.position));

  EventJourneyStep? nextStep(EventDetails details) {
    final ordered = routes(details);
    final current =
        details.currentStepId ??
        ordered.where((step) => step.isCurrent).firstOrNull?.id;
    final index = ordered.indexWhere((step) => step.id == current);
    final done = <int>{
      for (final step in details.callerParticipation?.stepJourneys ?? [])
        if (step.journey != null) step.stepId,
    };
    // The club's current step can still belong to yesterday.
    return ordered
        .skip(index < 0 ? 0 : index)
        .where((step) => !done.contains(step.id))
        .firstOrNull;
  }

  EventDetails forDay(EventDetails details) {
    final ordered = routes(details);
    return details.copyWith(
      event: details.event.copyWith(
        startDate: start,
        endDate: finish,
        name: title,
      ),
      currentStepId: ordered.firstOrNull?.id,
      currentJourney: ordered.firstOrNull?.journey,
      journeySteps: ordered,
    );
  }

  String? validate(Event event, TripPlan plan, String? original) {
    if (title.trim().isEmpty) return 'Donnez un nom à la journée.';
    if (!within(event) ||
        tripDate(start) != date ||
        tripDate(finish) != date ||
        !finish.isAfter(start)) {
      return 'Les horaires doivent se suivre dans la même journée et respecter les dates de la sortie.';
    }
    final others = plan.days.where((d) => d.date != original);
    if (others.any((d) => d.date == date)) return 'Cette journée existe déjà.';
    if (others.any((d) => d.steps.any(steps.contains))) {
      return 'Une étape appartient déjà à une autre journée.';
    }
    if (bookings.any(
      (b) => b.at != null && (b.at!.isBefore(start) || b.at!.isAfter(finish)),
    )) {
      return 'Placez les réservations entre le début et la fin de la journée.';
    }
    if (rooms.isNotEmpty && !bookings.any((b) => b.kind == 'stay')) {
      return 'Ajoutez un hébergement pour répartir les chambres.';
    }
    if (rooms.map((r) => r.name.trim().toLowerCase()).toSet().length !=
        rooms.length) {
      return 'Donnez des noms différents aux chambres.';
    }
    final guests = rooms.expand((r) => r.guests).toList();
    if (guests.toSet().length != guests.length ||
        guests.any((key) => !plan.members.containsKey(key))) {
      return 'Vérifiez la répartition des chambres.';
    }
    return null;
  }
}

class TripPlan {
  final int revision, self;
  final bool manager;
  final Map<String, String> members;
  final List<TripDay> days;
  const TripPlan({
    required this.revision,
    required this.self,
    required this.manager,
    required this.members,
    required this.days,
  });
  factory TripPlan.fromJson(JsonMap json) => TripPlan(
    revision: json['revision'],
    self: json['self'],
    manager: json['manager'],
    members: (json['members'] as Map).cast<String, String>(),
    days: [for (final day in json['days']) TripDay.fromJson(day)],
  );
  TripDay? on(String? date) => days.where((d) => d.date == date).firstOrNull;
  TripDay? forStep(int id) =>
      days.where((d) => d.steps.contains(id)).firstOrNull;
  int? get budget => days.every((d) => d.budget == null)
      ? null
      : days.fold<int>(0, (n, d) => n + (d.budget ?? 0));
  int get nights =>
      days.where((d) => d.bookings.any((b) => b.kind == 'stay')).length;
  Set<int> get assigned => days.expand((d) => d.steps).toSet();
  JsonMap snapshot(String? date) {
    final included = days.where((d) => date == null || d.date == date);
    final guests = included
        .expand((d) => d.rooms)
        .expand((r) => r.guests)
        .toSet();
    return {
      'revision': revision,
      'self': self,
      'manager': manager,
      'members': {for (final k in guests) k: members[k]!},
      'days': included.map((d) => d.toJson()).toList(),
    };
  }
}

class TripTotals {
  final int assigned, completed, meters, unknown;
  final int? spent;
  TripTotals._(
    this.assigned,
    this.completed,
    this.meters,
    this.unknown,
    this.spent,
  );
  factory TripTotals(TripPlan plan, EventDetails details, {TripDay? day}) {
    final selected = day?.steps.toSet() ?? plan.assigned;
    final routes = details.journeySteps.where((s) => selected.contains(s.id));
    final done = details.callerParticipation?.stepJourneys.where(
      (s) => s.journey != null && selected.contains(s.stepId),
    );
    final spent = day == null
        ? details.totalExpense
        : details.expenses
              ?.where((e) => tripDate(e.date) == day.date)
              .fold<int>(0, (total, e) => total + e.amount);
    return TripTotals._(
      routes.length,
      done?.length ?? 0,
      routes.fold<int>(0, (m, s) => m + (s.journey.totalDistance ?? 0)),
      routes.where((s) => s.journey.totalDistance == null).length,
      spent,
    );
  }
}
