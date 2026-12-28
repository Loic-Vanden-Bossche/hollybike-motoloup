import 'dart:typed_data';

import 'package:hollybike/event/trip/trip.dart' show tripDate;
import 'package:hollybike/event/types/event_details.dart';
import 'package:intl/intl.dart';

import '../logbook.dart';

abstract interface class MaintenanceSource {
  // Without a bike id the API returns only the active bike's reminders.
  Future<MaintenanceBook?> maintenance([int? bike, RiderJson? change]);
  Future<Uint8List> invoice(int bike, int id, String type);
}

enum ServiceKind {
  oil('Vidange'),
  tires('Pneus'),
  chain('Kit chaîne'),
  brakes('Freinage'),
  service('Révision'),
  inspection('Contrôle technique'),
  insurance('Assurance');

  final String label;
  const ServiceKind(this.label);
}

String serviceDate(String date) =>
    DateFormat('d MMM yyyy', 'fr_FR').format(DateTime.parse(date));

class ServiceEntry {
  final int id;
  final ServiceKind kind;
  final bool done;
  final String? date, invoice;
  final String note;
  final int? km, cents;

  ServiceEntry.fromJson(RiderJson row)
    : id = row['id'],
      invoice = row['invoice'],
      kind = ServiceKind.values.byName(row['entry']['kind']),
      done = row['entry']['done'],
      date = row['entry']['date'],
      km = row['entry']['km'],
      cents = row['entry']['cents'],
      note = row['entry']['note'] ?? '';

  String get limits => [
    if (km != null) kilometers(km! * 1000),
    if (date != null) serviceDate(date!),
  ].join(done ? '  ·  ' : ' ou ');

  int? remaining(int meters) => km == null ? null : km! * 1000 - meters;

  bool due(int meters, String day) =>
      !done &&
      ((km != null && remaining(meters)! <= 0) ||
          (date != null && date!.compareTo(day) <= 0));

  String triggeredLimits(int meters, String day) => [
    if (km != null && remaining(meters)! <= 0) kilometers(km! * 1000),
    if (date != null && date!.compareTo(day) <= 0) serviceDate(date!),
  ].join(' ou ');

  String countdown(int meters, DateTime today) {
    final left = remaining(meters);
    final days = date == null
        ? null
        : DateTime.parse('${date}T00:00:00Z')
              .difference(DateTime.utc(today.year, today.month, today.day))
              .inDays;
    if (due(meters, tripDate(today))) return 'Échéance atteinte';
    return [
      if (left != null)
        left < 1000 ? 'Moins de 1 km' : 'Dans ${kilometers(left)}',
      if (days != null) days == 1 ? 'Demain' : 'Dans $days jours',
    ].join('  ·  ');
  }
}

class MaintenanceBook {
  final int bike, revision, _serverMeters, _localMeters;
  int get recorded => _serverMeters + _localMeters;

  MaintenanceBook._withLocal(MaintenanceBook book, this._localMeters)
    : bike = book.bike,
      revision = book.revision,
      _serverMeters = book._serverMeters,
      name = book.name,
      reading = book.reading,
      measured = book.measured,
      entries = book.entries;

  MaintenanceBook withLocalMeters(int meters) =>
      meters == _localMeters ? this : MaintenanceBook._withLocal(this, meters);
  int get meters => (reading ?? 0) * 1000 + recorded;
  final String name;
  final int? reading;
  final DateTime? measured;
  final List<ServiceEntry> entries;

  MaintenanceBook.fromJson(RiderJson json, {this._localMeters = 0})
    : bike = json['bike'],
      name = json['name'],
      revision = json['revision'],
      reading = json['reading'],
      measured = json['measured'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(json['measured']),
      _serverMeters = json['meters'],
      entries = (json['rows'] as List)
          .cast<RiderJson>()
          .map(ServiceEntry.fromJson)
          .toList();

  List<ServiceEntry> reminders(DateTime now) {
    final today = tripDate(now);
    final rows = entries.where((e) => !e.done).toList();
    rows.sort((a, b) {
      final aDue = a.due(meters, today), bDue = b.due(meters, today);
      if (aDue != bDue) return aDue ? -1 : 1;
      final dates = (a.date ?? '9999').compareTo(b.date ?? '9999');
      if (dates != 0) return dates;
      return (a.km ?? 10000000).compareTo(b.km ?? 10000000);
    });
    return rows;
  }

  List<ServiceEntry> get history =>
      entries.where((e) => e.done).toList()..sort((a, b) {
        final days = b.date!.compareTo(a.date!);
        return days == 0 ? b.id.compareTo(a.id) : days;
      });
}

class DepartureCheck {
  final int distance;
  final bool partial;
  final List<ServiceEntry> before, during;

  DepartureCheck._(this.distance, this.partial, this.before, this.during);

  factory DepartureCheck(MaintenanceBook book, EventDetails details) {
    final start = details.event.startDate, end = details.event.endDate ?? start;
    final legs = details.journeySteps.isEmpty
        ? [details.currentJourney?.totalDistance ?? details.event.distance]
        : details.journeySteps.map((s) => s.journey.totalDistance);
    final distance = legs
        .whereType<int>()
        .where((m) => m > 0)
        .fold<int>(0, (a, b) => a + b);
    final before = <ServiceEntry>[], during = <ServiceEntry>[];
    for (final item in book.reminders(start)) {
      if (item.due(book.meters, tripDate(start))) {
        before.add(item);
      } else if (item.due(book.meters + distance, tripDate(end))) {
        during.add(item);
      }
    }
    return DepartureCheck._(
      distance,
      legs.any((m) => m == null || m <= 0),
      before,
      during,
    );
  }
}
