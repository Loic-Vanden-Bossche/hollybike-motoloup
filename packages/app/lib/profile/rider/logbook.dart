import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

typedef RiderJson = Map<String, dynamic>;

String kilometers(int meters) =>
    '${NumberFormat('#,##0.#', 'fr_FR').format(meters / 1000)} km';
String liters(int dl) => NumberFormat('0.#', 'fr_FR').format(dl / 10);

class Bike {
  final int id;
  final bool active;
  final String brand, model, fuel;
  final int year, cc, tankDl, consumptionDl;
  final Uint8List? photo;

  Bike.fromJson(RiderJson json)
    : id = json['id'],
      active = json['active'],
      brand = json['spec']['brand'],
      model = json['spec']['model'],
      year = json['spec']['year'],
      cc = json['spec']['cc'],
      tankDl = json['spec']['tankDl'],
      consumptionDl = json['spec']['consumptionDl'],
      fuel = json['spec']['fuel'],
      photo = json['photo'] == null ? null : base64Decode(json['photo']);

  String get title => '$brand $model';
  int get range => 100 * tankDl ~/ consumptionDl;
}

class Recording {
  final int id;
  final int? bike, event, meters;
  final DateTime date;
  final String title;

  Recording.fromJson(RiderJson json)
    : id = json['id'],
      bike = json['bike'],
      event = json['event'],
      meters = json['meters'],
      date = DateTime.fromMillisecondsSinceEpoch(json['date']),
      title = (json['title'] as String?)?.trim().isNotEmpty == true
          ? json['title']
          : 'Trajet du club';
}

class Logbook {
  final List<Bike> bikes;
  final List<Recording> records;
  final int companions;
  final int owner;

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

  Bike? get active => bikes.where((b) => b.active).firstOrNull;
  Bike? bike(int? id) => bikes.where((b) => b.id == id).firstOrNull;
  int distance([int? bike]) => records
      .where((r) => bike == null || r.bike == bike)
      .fold(0, (m, r) => m + (r.meters ?? 0));

  // Multiple recorded steps count as a single ride. Standalone recordings
  // have no shared event and keep their own identity.
  int get outings => records
      .map((r) => (r.event, r.event == null ? r.id : null))
      .toSet()
      .length;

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
  final prefs = {...previous}..remove('reading');
  if (bike == null) {
    for (final k in ['garage', 'bike', 'consumption', 'fuel', 'liters']) {
      prefs.remove(k);
    }
    return prefs;
  }
  prefs.addAll({
    'garage': signature,
    'fuel': bike.fuel,
    'liters': bike.tankDl / 10,
    'consumption': bike.consumptionDl / 10,
    'bike': {
      'name': bike.title,
      'tank': bike.tankDl / 10,
      'reserve': (previous['bike']?['reserve'] as num? ?? 25).clamp(
        0,
        bike.range ~/ 2,
      ),
    },
  });
  return prefs;
}
