import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'logbook.dart';

typedef RoadPoint = (double, double);
typedef RoadLine = List<RoadPoint>;

class RiderAtlas {
  final Map<int, List<RoadLine>> traces;
  final List<String> countries, departments, passes;
  final List<RoadLine> borders;
  final int uncharted;

  const RiderAtlas({
    this.traces = const {},
    this.countries = const [],
    this.departments = const [],
    this.passes = const [],
    this.borders = const [],
    this.uncharted = 0,
  });

  Iterable<RoadLine> get lines => traces.values.expand((e) => e);

  static Future<RiderAtlas> build(List<RiderJson> records, int total) async {
    if (records.isEmpty) return RiderAtlas(uncharted: total);
    final raw = await rootBundle.load('assets/ride_map/atlas.json.gz');
    return compute(_scan, (
      raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
      records,
      total,
    ));
  }
}

class _Box {
  double left = double.infinity, right = double.negativeInfinity;
  double low = double.infinity, high = double.negativeInfinity;

  void include(RoadPoint p) {
    left = math.min(left, p.$1);
    right = math.max(right, p.$1);
    low = math.min(low, p.$2);
    high = math.max(high, p.$2);
  }

  bool contains(RoadPoint p, [double margin = 0]) =>
      p.$1 >= left - margin &&
      p.$1 <= right + margin &&
      p.$2 >= low - margin &&
      p.$2 <= high + margin;

  bool touches(_Box other, [double margin = 0]) =>
      left <= other.right + margin &&
      right >= other.left - margin &&
      low <= other.high + margin &&
      high >= other.low - margin;
}

class _Region {
  final box = _Box();
  final paths = <RoadLine>[];
  final String name;

  _Region(List row) : name = row.first {
    for (final List ring in row[1]) {
      var x = 0, y = 0;
      final line = <RoadPoint>[];
      for (int i = 0; i < ring.length; i += 2) {
        x += ring[i] as int;
        y += ring[i + 1] as int;
        final point = (x / 10000, y / 10000);
        box.include(point);
        line.add(point);
      }
      paths.add(line);
    }
  }

  bool contains(RoadPoint p) {
    if (!box.contains(p)) return false;
    var inside = false;
    for (final path in paths) {
      var a = path.last;
      for (final b in path) {
        if ((a.$2 > p.$2) != (b.$2 > p.$2) &&
            p.$1 < (b.$1 - a.$1) * (p.$2 - a.$2) / (b.$2 - a.$2) + a.$1) {
          inside = !inside;
        }
        a = b;
      }
    }
    return inside;
  }
}

// Only count a pass near the interior of a continuous track. Never bridge
// disconnected legs or infer a crossing through a long GPS outage.
bool nearPass(RoadLine track, RoadPoint pass) {
  final k = 111320 * math.cos(pass.$2 * math.pi / 180);
  for (var i = 1; i < track.length; i++) {
    final a = track[i - 1], b = track[i];
    final x = (a.$1 - pass.$1) * k, y = (a.$2 - pass.$2) * 111320;
    if (x.abs() > 2200 || y.abs() > 2200) continue;
    final dx = (b.$1 - a.$1) * k, dy = (b.$2 - a.$2) * 111320;
    final squared = dx * dx + dy * dy;
    if (squared == 0 || squared > 4000000) continue;
    final t = (-(x * dx + y * dy) / squared).clamp(0.0, 1.0);
    if ((i == 1 && t == 0) || (i == track.length - 1 && t == 1)) continue;
    final u = x + t * dx, v = y + t * dy;
    if (u * u + v * v <= 180 * 180) return true;
  }
  return false;
}

RiderAtlas _scan((Uint8List, List<RiderJson>, int) input) {
  final data = jsonDecode(utf8.decode(gzip.decode(input.$1))) as RiderJson;
  final traces = <int, List<RoadLine>>{};
  final envelope = _Box();
  for (final row in input.$2) {
    final lines = <RoadLine>[];
    for (final List line in row['lines']) {
      if (line.length < 2) continue;
      final path = <RoadPoint>[];
      for (final List point in line) {
        final p = ((point[0] as num).toDouble(), (point[1] as num).toDouble());
        path.add(p);
        envelope.include(p);
      }
      lines.add(path);
    }
    if (lines.isNotEmpty) traces[row['id']] = lines;
  }
  final borders = <RoadLine>[];
  final countryNames = <String>{}, departmentNames = <String>{};
  final passes = <String, String>{};
  final passList = (data['passes'] as List)
      .where((p) => envelope.contains((p[2], p[3]), .03))
      .toList();
  List<_Region> regions(String key) => (data[key] as List)
      .cast<List>()
      .map(_Region.new)
      .where((r) => envelope.touches(r.box, 1))
      .toList();
  final departments = regions('departments');
  final countries = regions('countries');
  for (final area in [...departments, ...countries]) {
    if (area.name != 'France') borders.addAll(area.paths);
  }
  for (final line in traces.values.expand((e) => e)) {
    final box = _Box();
    line.forEach(box.include);
    for (final raw in passList) {
      final p = (raw[2] as double, raw[3] as double);
      if (!passes.containsKey(raw[0]) &&
          box.contains(p, .03) &&
          nearPass(line, p)) {
        passes[raw[0]] = raw[1];
      }
    }
    final localDepartments = departments
        .where((r) => r.box.touches(box))
        .toList();
    final foreign = countries
        .where((r) => r.box.touches(box) && r.name != 'France')
        .toList();
    // Require at least two recorded samples in a region. Use the more precise
    // French departmental boundary where both datasets overlap.
    final inFrance = List<bool>.filled(line.length, false);
    for (final area in localDepartments) {
      var hits = 0;
      for (var i = 0; i < line.length; i++) {
        if (area.contains(line[i])) {
          inFrance[i] = true;
          hits++;
        }
      }
      if (hits >= 2) {
        departmentNames.add(area.name);
        countryNames.add('France');
      }
    }
    for (final area in foreign) {
      if (countryNames.contains(area.name)) continue;
      var hits = 0;
      for (var i = 0; i < line.length; i++) {
        if (!inFrance[i] && area.contains(line[i]) && ++hits >= 2) {
          countryNames.add(area.name);
          break;
        }
      }
    }
  }
  return RiderAtlas(
    traces: traces,
    borders: borders,
    uncharted: input.$3 - traces.length,
    countries: countryNames.toList()..sort(),
    departments: departmentNames.toList()..sort(),
    passes: passes.values.toList()..sort(),
  );
}
