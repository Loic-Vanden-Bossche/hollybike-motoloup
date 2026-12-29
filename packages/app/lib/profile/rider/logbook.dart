import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:hollybike/cycling/cycle_profile.dart';

typedef RiderJson = Map<String, dynamic>;

String kilometers(int meters) =>
    '${NumberFormat('#,##0.#', 'fr_FR').format(meters / 1000)} km';
String liters(int dl) => NumberFormat('0.#', 'fr_FR').format(dl / 10);

class Bike {
  final int id;
  final bool active, archived;
  final String brand, model;
  final String? fuel;
  final int? year, cc, tankDl, consumptionDl, services;
  final Uint8List? photo;

  Bike.fromJson(RiderJson json)
    : id = json['id'],
      active = json['active'] && json['archived'] != true,
      archived = json['archived'] == true,
      services = json['services'],
      brand = json['spec']['brand'],
      model = json['spec']['model'],
      year = json['spec']['year'],
      cc = json['spec']['cc'],
      tankDl = json['spec']['tankDl'],
      consumptionDl = json['spec']['consumptionDl'],
      fuel = json['spec']['fuel'],
      photo = json['photo'] == null ? null : base64Decode(json['photo']);

  String get title => '$brand $model';
  String get details =>
      [if (year != null) '$year', if (cc != null) '$cc cm³', ?fuel].join(' · ');
  int? get range {
    final tank = tankDl;
    final consumption = consumptionDl;
    if (tank == null || tank <= 0 || consumption == null || consumption <= 0) {
      return null;
    }
    return 100 * tank ~/ consumption;
  }
}

class Recording {
  final CycleProfile? cycle;
  String get activity => cycle?.activity ?? 'moto';
  final int id;
  final int? bike, event, meters, seconds;
  final num? ascent, summit;
  final String? eventName, step, destination;
  final DateTime date;
  final String title;

  // Steps of one event share a ride. Standalone trips keep their own ID.
  (int?, int?) get outing => (event, event == null ? id : null);

  Recording.fromJson(RiderJson json)
    : id = json['id'],
      cycle = CycleProfile.read(json),
      bike =
          json['activity'] != null && json['activity'] != 'moto' ||
              json['cycle'] != null ||
              json['bike'] == 0
          ? null
          : json['bike'],
      event = json['event'],
      meters = json['meters'],
      seconds = json['seconds'],
      ascent = json['ascent'],
      summit = json['summit'],
      eventName = json['outing'],
      step = json['step'],
      destination = json['destination'],
      date = DateTime.fromMillisecondsSinceEpoch(json['date']),
      title = (json['title'] as String?)?.trim().isNotEmpty == true
          ? json['title']
          : 'Trajet du club';

  String get label {
    if (step?.trim().isNotEmpty == true) return step!.trim();
    final prefix = '$eventName x ';
    if (eventName != null &&
        title.startsWith(prefix) &&
        title.length > prefix.length) {
      return title.substring(prefix.length);
    }
    return title;
  }
}

class Logbook {
  final List<Bike> bikes;
  final List<Recording> records;
  final int companions;
  final int owner;

  // Records are newest first. Garage and companion totals have no historical
  // dates, so use the same values on both sides of a ride comparison.
  Logbook.history(Logbook book, int start)
    : owner = book.owner,
      companions = book.companions,
      bikes = book.bikes,
      records = book.records.sublist(start);

  Logbook.local(this.owner, Iterable<RiderJson> rides)
    : bikes = const [],
      companions = 0,
      records = rides.map(Recording.fromJson).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  Logbook.withPersonal(Logbook club, Iterable<RiderJson> rides)
    : owner = club.owner,
      companions = club.companions,
      bikes = club.bikes,
      records = [
        ...club.records.where((r) => r.id > 0),
        ...rides.map(Recording.fromJson),
      ]..sort((a, b) => b.date.compareTo(a.date));

  Logbook.fromJson(RiderJson json)
    : owner = json['owner'],
      companions = json['companions'],
      bikes = (json['bikes'] as List)
          .cast<RiderJson>()
          .map(Bike.fromJson)
          .toList(),
      records =
          (json['records'] as List)
              .cast<RiderJson>()
              .map(Recording.fromJson)
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date));

  Iterable<Bike> get available => bikes.where((b) => !b.archived);
  Bike? get active => available.where((b) => b.active).firstOrNull;
  Bike? bike(int? id) => bikes.where((b) => b.id == id).firstOrNull;
  int distance([int? bike]) => records
      .where((r) => bike == null || r.bike == bike)
      .fold(0, (m, r) => m + (r.meters ?? 0));

  int get outings => records.map((r) => r.outing).toSet().length;

  int years(DateTime now) {
    if (records.isEmpty) return 0;
    final start = records.last.date;
    final anniversary = DateTime(now.year, start.month, start.day);
    return (now.year - start.year - (now.isBefore(anniversary) ? 1 : 0)).clamp(
      0,
      999,
    );
  }
}

/// Switching bikes invalidates the last range reading. Selecting no bike
/// never erases a standalone configuration made in the fuel assistant.
RiderJson? fuelForBike(Bike? bike, RiderJson previous, {bool force = false}) {
  if (bike?.archived == true) bike = null;
  final old = previous['garage'];
  final signature = bike == null
      ? null
      : jsonEncode([
          bike.id,
          bike.title,
          bike.tankDl,
          bike.consumptionDl,
          bike.fuel,
        ]);
  if (old == signature && (!force || bike == null)) return null;
  // The persisted signature also includes the display label. Renaming a bike
  // must preserve the reading and any manual fuel assistant settings.
  if (bike != null && old is String && previous['bike'] is Map) {
    try {
      final before = jsonDecode(old);
      if (before is List &&
          before.length == 5 &&
          before[0] == bike.id &&
          before[2] == bike.tankDl &&
          before[3] == bike.consumptionDl &&
          before[4] == bike.fuel) {
        return {
          ...previous,
          'garage': signature,
          'bike': {
            ...(previous['bike'] as Map).cast<String, dynamic>(),
            'name': bike.title,
          },
        };
      }
    } on FormatException {
      // Unknown bike configuration. Do not retain an unverified reading.
    }
  }
  final prefs = {...previous};
  for (final k in [
    'reading',
    'garage',
    'bike',
    'consumption',
    'fuel',
    'liters',
  ]) {
    prefs.remove(k);
  }
  if (bike == null) return prefs;
  final range = bike.range;
  final tank = bike.tankDl;
  final consumption = bike.consumptionDl;
  prefs.addAll({
    'garage': signature,
    'fuel': ?bike.fuel,
    if (tank != null) 'liters': tank / 10,
    if (consumption != null) 'consumption': consumption / 10,
    'bike': {
      'name': bike.title,
      if (tank != null) 'tank': tank / 10,
      // Price comparison has its own defaults. Never treat them as vehicle specs.
      if (consumption == null) 'needsConsumption': true,
      if (bike.fuel == null) 'needsFuel': true,
      if (range != null)
        'reserve': (previous['bike']?['reserve'] as num? ?? 25).clamp(
          0,
          range ~/ 2,
        ),
    },
  });
  return prefs;
}
