import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

import 'solo_plan.dart';
import 'solo_ride.dart';

/// Private analysis of a finished journal, including recordings predating sync.
/// Public route copies still use SoloRide.trace(), which only exposes geometry.
class SoloReport {
  final UserJourney journey;
  final RideSummary summary;
  final List<Point> path;
  final Map<Point, (int, String)> _replays;

  final List<int> times;
  final Set<int> gaps;
  final Map<String, int> movement;
  SoloReport._(
    this.journey,
    this.summary,
    this.path,
    this._replays,
    this.times,
    this.gaps,
    this.movement,
  );

  // sections() slices the list but retains the original point objects. Two
  // sections starting at the same GPS position can have different telemetry.
  String replay(List<Point> section) {
    final entry = _replays[section.firstOrNull];
    return entry != null && entry.$1 == section.length
        ? entry.$2
        : geometry(section);
  }

  static Future<SoloReport> load(SoloRide ride) =>
      _read(ride.dir.path, ride.record, ride.breaks.toSet());

  // Don't capture the live ride / its listeners in the isolate. Pre-encode
  // each section here, so opening the map never serializes a 16k-point journal.
  static Future<SoloReport> _read(
    String dir,
    RideData record,
    Set<int> breaks,
  ) => Isolate.run(() async {
    final log = await Recording.read(File('$dir/track.open'), repair: false);
    if (log.fixes.length < 2) throw const FormatException('Tracé incomplet');
    final fixes = log.fixes.map(_Fix.new).toList();
    final cycle = CycleProfile.read(record);
    final road = _analyse(fixes, breaks, cycle);
    final speeds = fixes.map((f) => f.speed).nonNulls.toList();
    final forces = fixes.map((f) => f.gForce).nonNulls.toList();
    final altitudes = fixes.map((f) => f.altitude).nonNulls.toList();
    final journey = UserJourney(
      id: record['id'],
      name: record['title'],
      file: '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(record['date']),
      totalDistance: record['meters'],
      totalTime: record['seconds'],
      totalElevationGain: (record['ascent'] as int).toDouble(),
      totalElevationLoss: altitudes.length == fixes.length
          ? fixes.fold<double>(0, (v, f) => v + f.loss)
          : null,
      minElevation: altitudes.isEmpty ? null : altitudes.reduce(math.min),
      maxElevation: altitudes.isEmpty ? null : altitudes.reduce(math.max),
      avgSpeed: speeds.isEmpty
          ? null
          : speeds.reduce((a, b) => a + b) / speeds.length,
      maxSpeed: speeds.isEmpty ? null : speeds.reduce(math.max),
      avgGForce: forces.isEmpty
          ? null
          : forces.reduce((a, b) => a + b) / forces.length,
      maxGForce: forces.isEmpty ? null : forces.reduce(math.max),
      isBetterThan: null,
    );
    final summary = RideSummary.read({
      'id': journey.id,
      'name': 'Vous',
      'mine': true,
      'distance': journey.totalDistance,
      'seconds': journey.totalTime,
      'gain': journey.totalElevationGain,
      'summit': journey.maxElevation,
      'road': road,
    });
    final path = [for (final fix in fixes) fix.point];
    final replays = <Point, (int, String)>{};
    var start = 0;
    for (final section in sections(path, breaks.toList())) {
      start = path.indexOf(section.first, start);
      final end = start + section.length;
      replays[section.first] = (
        section.length,
        _replay(section, fixes.sublist(start, end), cycle),
      );
      start = end;
    }
    return SoloReport._(
      journey,
      summary,
      path,
      replays,
      [for (final f in fixes) f.ms],
      {
        for (final (i, f) in fixes.indexed)
          if (f.gap) i,
      },
      {
        for (final key in [
          'moving',
          'pedal',
          'walk',
          'carry',
          'slow',
          'stopped',
          'unknown',
        ])
          key: road[key] ?? 0,
      },
    );
  });
}

class _Fix {
  final int ms;
  final Point point;
  final double? altitude, accuracy, acceleration;
  double? get gForce => acceleration == null ? null : acceleration! / 9.80665;
  double? speed, heading, jerk, elevationDelta;
  bool gap = true;
  double seconds = 0, distance = 0, gain = 0, loss = 0;
  _Fix(List<int> raw)
    : ms = raw.first,
      point = [raw[1] / 1e5, raw[2] / 1e5],
      altitude = raw.length > 3 ? raw[3] / 10 : null,
      accuracy = raw.length > 4 ? raw[4] / 10 : null,
      acceleration = raw.length > 6 && raw[6] >= 0 && raw[6] <= 3500
          ? raw[6] / 100
          : null,
      speed = raw.length > 5 && raw[5] >= 0 && raw[5] <= 15000
          ? raw[5] / 100
          : null;
}

String _replay(List<Point> section, List<_Fix> fixes, CycleProfile? cycle) {
  var distance = 0.0, gain = 0.0, loss = 0.0;
  return geometry(
    section,
    properties: {
      if (cycle != null) ...{'activity': cycle.activity, 'kph': cycle.kph},
      'coordTimes': [
        for (final f in fixes)
          DateTime.fromMillisecondsSinceEpoch(
            f.ms,
            isUtc: true,
          ).toIso8601String(),
      ],
      'rawAltitude': [for (final f in fixes) f.altitude],
      'speed': [for (final f in fixes) f.speed],
      'accuracyM': [for (final f in fixes) f.accuracy],
      'rawLongitude': [for (final f in fixes) f.point[0]],
      'rawLatitude': [for (final f in fixes) f.point[1]],
      'headingDeg': [for (final f in fixes.skip(1)) f.heading],
      'elevationDeltaM': [for (final f in fixes.skip(1)) f.elevationDelta],
      if (fixes.any((f) => f.acceleration != null)) ...{
        'linearAccelerationMps2': [for (final f in fixes) f.acceleration],
        'gForce': [for (final f in fixes) f.gForce],
        'jerkMps3': [for (final f in fixes.skip(1)) f.jerk],
      },
      'dtSeconds': [for (final f in fixes) f.seconds],
      'segmentDistanceM': [for (final f in fixes) f.distance],
      'cumulativeDistanceM': [for (final f in fixes) distance += f.distance],
      'cumulativeElevationGainM': [for (final f in fixes) gain += f.gain],
      'cumulativeElevationLossM': [for (final f in fixes) loss += f.loss],
    },
  );
}

/// Match services/journey/RoadProfile.kt on the original phone fixes. A manual
/// pause has no measured segment, including when both ends are near each other.
RideData _analyse(List<_Fix> fixes, Set<int> breaks, CycleProfile? cycle) {
  final totals = <String, double>{};
  final bends = _Bends();
  var moving = 0.0, stopped = 0.0, unknown = 0.0, stop = 0.0, pauses = 0;
  var distance = 0.0, analysed = 0.0;
  var altitude = fixes.first.altitude;
  for (var i = 1; i < fixes.length; i++) {
    final a = fixes[i - 1], b = fixes[i];
    if (breaks.contains(i)) {
      bends.reset();
      stop = 0;
      altitude = b.altitude;
      continue;
    }
    final dt = b.seconds = (b.ms - a.ms) / 1000;
    final delta = b.point[0] - a.point[0];
    final x =
        (delta - 360 * (delta / 360).round()) *
        111195 *
        math.cos((a.point[1] + b.point[1]) * math.pi / 360);
    final y = (b.point[1] - a.point[1]) * 111195;
    final length = b.distance = math.sqrt(x * x + y * y);
    distance += length;

    // Apply the same altitude deadband and movement filter as SoloRide.update.
    final alt = b.altitude;
    if (alt != null &&
        altitude != null &&
        length > 2 &&
        length < dt * 100 &&
        (b.speed == null || b.speed! > .45)) {
      final change = alt - altitude;
      if (change.abs() >= 5) {
        if (change > 0) {
          b.gain = change.roundToDouble();
        } else {
          b.loss = -change.roundToDouble();
        }
        altitude = alt;
      }
    }

    final gap =
        dt <= 0 ||
        dt > 30 ||
        length > 85 * dt ||
        (a.accuracy ?? 0) > 35 ||
        (b.accuracy ?? 0) > 35;
    b.gap = gap;
    if (!gap) {
      if (length > 0) b.heading = math.atan2(y, x) * 180 / math.pi;
      if (a.altitude != null && b.altitude != null) {
        b.elevationDelta = b.altitude! - a.altitude!;
      }
      if (a.acceleration != null && b.acceleration != null) {
        b.jerk = (b.acceleration! - a.acceleration!) / dt;
      }
      // -1 marks an unavailable GPS speed. Use the adjacent valid segment
      // only, never infer motion across a tunnel, pause or location jump.
      b.speed ??= length / dt;
      if (i == 1 || breaks.contains(i - 1)) a.speed ??= length / dt;
    }
    final override = cycle?.walking
        .where((w) => a.ms >= w.from && b.ms <= w.to)
        .lastOrNull;
    final still =
        override == null &&
        b.speed != null &&
        b.speed! < (cycle == null ? 1.5 : .35);
    if (cycle != null && !gap && !still) {
      final mode = override?.mode ?? 'pedal';
      totals[mode] = (totals[mode] ?? 0) + dt;
      if (mode == 'pedal' && b.speed != null && b.speed! < 1.5) {
        totals['slow'] = (totals['slow'] ?? 0) + dt;
      }
    }
    if (!gap && still) {
      stopped += dt;
      if (stop < 60 && stop + dt >= 60) pauses++;
      stop += dt;
    } else {
      stop = 0;
      if (gap) {
        if (dt > 0) unknown += dt;
      } else {
        moving += dt;
      }
    }
    final sparse = length > 100 && (dt > 6 || length > 150);
    if (gap || sparse || stop >= 10) {
      bends.reset();
    } else if (!still) {
      analysed += length;
      bends.segment(x, y, length, distance - length);
    }
  }
  bends.reset();
  final covered =
      analysed.round() >= 200 &&
      analysed >= distance * .75 &&
      bends.samples >= analysed / 32;
  final sectors = List.filled(12, 0);
  if (covered) {
    for (final at in bends.locations) {
      sectors[(at * sectors.length / distance).floor().clamp(
        0,
        sectors.length - 1,
      )]++;
    }
  }
  return {
    if (covered) ...{
      'left': bends.left,
      'right': bends.right,
      'hairpins': bends.pins,
      'sectors': sectors,
    },
    if (moving + stopped > 0 || cycle != null) ...{
      for (final entry in totals.entries) entry.key: entry.value.round(),
      'moving': moving.round(),
      'stopped': stopped.round(),
      'pauses': pauses,
      'unknown': unknown.round(),
    },
  };
}

// A fixed 20 m step makes bend counts independent of the GPS polling rate.
class _Bends {
  int left = 0, right = 0, pins = 0, samples = 0;
  final locations = <double>[];
  double _x = 0, _y = 0, _pending = 0, _angle = 0, _last = 0;
  double? _heading;
  int _straight = 0;

  void segment(double dx, double dy, double length, double start) {
    var offset = 0.0;
    while (offset < length) {
      final part = math.min(20 - _pending, length - offset);
      _x += dx * part / length;
      _y += dy * part / length;
      offset += part;
      _pending += part;
      if (_pending < 19.99999) continue;
      if (_x * _x + _y * _y >= 100) {
        _sample(math.atan2(_y, _x) * 180 / math.pi, start + offset - 20);
      } else {
        reset();
      }
      _x = _y = _pending = 0;
    }
  }

  void _sample(double heading, double at) {
    samples++;
    final previous = _heading;
    _heading = heading;
    if (previous == null) return;
    final change = (heading - previous + 540) % 360 - 180;
    if (change.abs() < 5) {
      if (++_straight >= 2) _finish();
      return;
    }
    if (change * _angle < 0) _finish();
    _straight = 0;
    _angle += change;
    _last = at;
  }

  void _finish() {
    if (_angle.abs() >= 35) {
      if (_angle > 0) {
        left++;
      } else {
        right++;
      }
      if (_angle.abs() >= 135) pins++;
      locations.add(_last);
    }
    _angle = 0;
    _straight = 0;
  }

  void reset() {
    _finish();
    _x = _y = _pending = 0;
    _heading = null;
  }
}
