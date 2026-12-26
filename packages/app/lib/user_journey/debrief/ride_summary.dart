import 'package:intl/intl.dart';

import '../type/user_journey.dart';

typedef RideData = Map<String, dynamic>;

final _whole = NumberFormat('#,##0', 'fr_FR');
final _fraction = NumberFormat('#,##0.#', 'fr_FR');

String rideNumber(num n, {int decimals = 1}) =>
    (decimals == 0 ? _whole : _fraction).format(n);

String rideDistance(num meters) => meters.abs() < 1000
    ? '${rideNumber(meters, decimals: 0)} m'
    : '${rideNumber(meters / 1000)} km';

String rideTime(num value) {
  final seconds = value.round();
  final minutes = seconds ~/ 60;
  if (minutes == 0) return '$seconds s';
  if (minutes < 60) return '$minutes min';
  return '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
}

class RideSummary {
  final int id;
  final String name;
  final bool mine;
  final num? distance, seconds, gain, summit;
  final int? left, right, hairpins, moving, stopped, pauses, unknown;
  final List<int> sectors;

  RideSummary.read(RideData row)
    : id = row['id'],
      name = row['name'],
      mine = row['mine'],
      distance = row['distance'],
      seconds = row['seconds'],
      gain = row['gain'],
      summit = row['summit'],
      left = row['road']?['left'],
      right = row['road']?['right'],
      hairpins = row['road']?['hairpins'],
      moving = row['road']?['moving'],
      stopped = row['road']?['stopped'],
      pauses = row['road']?['pauses'],
      unknown = row['road']?['unknown'],
      sectors = List<int>.from(row['road']?['sectors'] ?? const []);

  factory RideSummary.local(UserJourney j, String? rider) => RideSummary.read({
    'id': j.id,
    'name': rider ?? 'Vous',
    'mine': rider == null,
    'distance': j.totalDistance,
    'seconds': j.totalTime,
    'gain': j.totalElevationGain,
    'summit': j.maxElevation,
  });

  String get label => mine ? 'Vous' : name;
  int? get turns => left == null || right == null ? null : left! + right!;
  double? get density =>
      turns == null || (distance ?? 0) <= 0 ? null : turns! * 10000 / distance!;
}

enum RideMetric {
  density('Virages / 10 km'),
  turns('Virages'),
  hairpins('Dont épingles'),
  distance('Distance'),
  gain('Dénivelé positif'),
  summit('Point culminant'),
  moving('En selle'),
  stopped('À l’arrêt'),
  pauses('Pauses ≥ 1 min'),
  duration('Durée totale');

  final String title;
  const RideMetric(this.title);

  num? read(RideSummary ride) => switch (this) {
    density => ride.density,
    turns => ride.turns,
    hairpins => ride.hairpins,
    distance => ride.distance,
    gain => ride.gain,
    summit => ride.summit,
    moving => ride.moving,
    stopped => ride.stopped,
    pauses => ride.pauses,
    duration => ride.seconds,
  };

  // Keep the delta consistent with the precision shown in both columns.
  num displayValue(num v) => switch (this) {
    moving || stopped || duration => v < 60 ? v.round() : (v ~/ 60) * 60,
    distance => v < 1000 ? v.round() : (v / 100).round() * 100,
    summit || gain => v.round(),
    _ => (v * 10).round() / 10,
  };

  String format(num value) => switch (this) {
    moving || stopped || duration => rideTime(value),
    distance => rideDistance(value),
    summit || gain => '${rideNumber(value, decimals: 0)} m',
    _ => rideNumber(value),
  };

  // Each measure has its own sample size. Absent sensor data is never a zero.
  ({num value, int count})? median(Iterable<RideSummary> others) {
    final values = others.map(read).nonNulls.toList()..sort();
    if (values.isEmpty) return null;
    final mid = values.length ~/ 2;
    final value = values.length.isOdd
        ? values[mid]
        : (values[mid - 1] + values[mid]) / 2;
    return (value: value, count: values.length);
  }
}
