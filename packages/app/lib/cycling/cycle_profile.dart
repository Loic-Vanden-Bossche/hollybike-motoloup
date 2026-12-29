import 'dart:convert';
import 'dart:math' as math;

import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:shared_preferences/shared_preferences.dart';

const cycleLabels = {
  'road': 'Route',
  'leisure': 'Balade et voie verte',
  'hybrid': 'VTC',
  'gravel': 'Gravel',
  'mtb': 'VTT',
};
const assistLabels = {'eco': 'Éco', 'normal': 'Normal', 'boost': 'Renforcé'};
const technicalLabels = {
  'easy': 'Facile',
  'moderate': 'Modéré',
  'hard': 'Difficile',
};
const movementLabels = {
  'walk': 'Vélo poussé',
  'carry': 'Portage',
  'pedal': 'Pédalage',
};
typedef CycleInterval = ({int from, int to, String mode});

// Keep the full precision for editing and avoid group separators in number fields.
String cycleNumber(num value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString().replaceFirst('.', ',');

/// Snapshot taken at departure. A garage edit never rewrites past rides.
class CycleProfile {
  final String activity, name, assistance, technical;
  final double kph, load;
  final bool electric;
  final int? batteryWh, charge, at;
  final int trailPercent;
  final List<CycleInterval> walking;
  const CycleProfile({
    required this.activity,
    this.name = 'Vélo de location',
    double? kph,
    this.electric = false,
    this.load = 0,
    this.assistance = 'normal',
    this.batteryWh,
    this.charge,
    this.at,
    this.technical = 'easy',
    this.trailPercent = 40,
    this.walking = const [],
  }) : assert(activity != 'moto'),
       kph =
           kph ??
           (activity == 'road'
               ? 23.0
               : activity == 'leisure'
               ? 14.0
               : activity == 'hybrid'
               ? 17.0
               : activity == 'gravel'
               ? 16.0
               : 11.0);

  String get label => cycleLabels[activity] ?? 'Vélo';
  bool get offroad => activity == 'gravel' || activity == 'mtb';
  String get summary => [
    label,
    name,
    electric ? 'Assistance ${assistLabels[assistance]}' : 'Sans assistance',
    if (load > 0) '${cycleNumber(load)} kg de bagages',
  ].join(' · ');
  Map<String, dynamic> toJson() => {
    'activity': activity,
    'name': name,
    'kph': kph,
    'electric': electric,
    'load': load,
    'assistance': assistance,
    'batteryWh': ?batteryWh,
    'charge': ?charge,
    'at': ?at,
    'trailPercent': trailPercent,
    'technical': technical,
    if (walking.isNotEmpty)
      'walking': [
        for (final w in walking) [w.from, w.to, w.mode],
      ],
  };

  static CycleProfile? read(Map data) {
    final raw = data['cycle'];
    final activity = data['activity'] ?? (raw is Map ? raw['activity'] : null);
    if (activity == null || activity == 'moto') return null;
    return CycleProfile.fromJson({
      if (raw is Map) ...raw,
      'activity': activity,
    });
  }

  factory CycleProfile.fromJson(Map data) {
    final activity = data['activity'];
    if (!cycleLabels.containsKey(activity)) {
      throw const FormatException('Pratique vélo inconnue.');
    }
    num? number(String key, num low, num high) {
      final n = data[key];
      return n is num && n.isFinite && n >= low && n <= high ? n : null;
    }

    final name = data['name'];
    return CycleProfile(
      activity: activity,
      name: name is String && name.trim().isNotEmpty && name.length <= 60
          ? name.trim()
          : 'Vélo de location',
      kph: number('kph', 3, 60)?.toDouble(),
      electric: data['electric'] == true,
      load: number('load', 0, 150)?.toDouble() ?? 0,
      batteryWh: number('batteryWh', 1, 5000)?.toInt(),
      charge: number('charge', 0, 100)?.toInt(),
      at: number('at', 1, 8640000000000000)?.toInt(),
      assistance: assistLabels.containsKey(data['assistance'])
          ? data['assistance']
          : 'normal',
      technical: technicalLabels.containsKey(data['technical'])
          ? data['technical']
          : 'easy',
      trailPercent: number('trailPercent', 0, 100)?.toInt() ?? 40,
      walking: [
        if (data['walking'] is List)
          for (final w in (data['walking'] as List).take(100))
            if (w is List &&
                w.length == 3 &&
                w[0] is int &&
                w[1] is int &&
                w[1] > w[0] &&
                movementLabels.containsKey(w[2]))
              (from: w[0] as int, to: w[1] as int, mode: w[2] as String),
      ],
    );
  }

  CycleProfile withIntervals(List<CycleInterval> intervals) =>
      CycleProfile.fromJson({
        ...toJson(),
        'walking': [
          for (final s in intervals) [s.from, s.to, s.mode],
        ],
      });

  /// Planning envelope only. Reserve 15% of available energy and model
  /// vertical work separately, without assuming downhill regeneration.
  ({int low, int high})? range({double distanceKm = 0, double climb = 0}) {
    if (!electric || batteryWh == null || charge == null) return null;
    final usable = batteryWh! * charge! / 100 * .85;
    final base = switch (assistance) {
      'eco' => 6.0,
      'boost' => 13.0,
      _ => 9.0,
    };
    final rise = distanceKm > 0 ? math.max(0, climb) / distanceKm : 0;
    final whPerKm = base * (1 + load / 150) + (100 + load) * 9.81 * rise / 3600;
    return (
      low: (usable / (whPerKm * 1.3)).floor(),
      high: (usable / (whPerKm * .8)).floor(),
    );
  }
}

/// Private local preferences are scoped like the owner's offline packs.
class CycleGarage {
  final String _key;
  CycleGarage(SessionKey session)
    : _key = 'cycles.v1.${accountFolder(session)}';
  Future<List<CycleProfile>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final list = <CycleProfile>[];
    for (final entry in prefs.getStringList(_key) ?? const <String>[]) {
      try {
        list.add(CycleProfile.fromJson(jsonDecode(entry) as Map));
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
    return list;
  }

  Future<void> put(CycleProfile profile, {CycleProfile? previous}) async {
    final profiles = await load();
    profiles.removeWhere(
      (p) => p.name == previous?.name && p.activity == previous?.activity,
    );
    profiles.removeWhere(
      (p) => p.name == profile.name && p.activity == profile.activity,
    );
    profiles.insert(0, profile.withIntervals([]));
    await _save(profiles);
  }

  Future<void> remove(CycleProfile profile) async {
    final profiles = await load();
    profiles.removeWhere(
      (p) => p.name == profile.name && p.activity == profile.activity,
    );
    await _save(profiles);
  }

  Future<void> _save(List<CycleProfile> profiles) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setStringList(_key, profiles.map(jsonEncode).toList())) {
      throw const FormatException('Impossible d’enregistrer le vélo.');
    }
  }
}
