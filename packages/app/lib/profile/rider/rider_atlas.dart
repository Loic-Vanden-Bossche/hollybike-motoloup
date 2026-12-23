import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'logbook.dart';

typedef RoadPoint = (double, double);
typedef RoadLine = List<RoadPoint>;

enum PlaceKind { department, country, pass }

typedef AtlasPlace = ({PlaceKind kind, String name, RoadPoint? point});

class RiderAtlas {
  final Map<int, List<RoadLine>> traces;
  final Map<String, List<RoadLine>> regions;
  final Map<String, Rect> regionBounds;
  // A pass can occur on several rides. Keep its actual coordinates and the
  // recording IDs together, even for personal rides that never leave the phone.
  final Map<AtlasPlace, Set<int>> visits;
  final int uncharted;

  const RiderAtlas({
    this.traces = const {},
    this.visits = const {},
    this.regions = const {},
    this.regionBounds = const {},
    this.uncharted = 0,
  });

  Iterable<RoadLine> get lines => traces.values.expand((e) => e);

  List<AtlasPlace> places(PlaceKind kind) =>
      visits.keys.where((p) => p.kind == kind).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
  List<String> get countries =>
      places(PlaceKind.country).map((p) => p.name).toList();
  List<String> get departments =>
      places(PlaceKind.department).map((p) => p.name).toList();
  List<String> get passes => places(PlaceKind.pass).map((p) => p.name).toList();

  RiderAtlas only(Iterable<int> recordings) {
    final ids = recordings.toSet();
    final selected = {for (final id in ids) id: ?traces[id]};
    return RiderAtlas(
      traces: selected,
      regions: regions,
      regionBounds: regionBounds,
      visits: {
        for (final entry in visits.entries)
          if (entry.value.any(selected.containsKey))
            entry.key: entry.value.intersection(ids),
      },
      uncharted: ids.length - selected.length,
    );
  }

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
      var path = <RoadPoint>[];
      void finish() {
        if (path.length >= 2) {
          path.forEach(envelope.include);
          lines.add(path);
        }
        path = [];
      }

      for (final point in line) {
        if (point case [num x, num y, ...]
            when x.abs() <= 180 && y.abs() <= 90) {
          path.add((x.toDouble(), y.toDouble()));
        } else {
          // A bad GPS sample is a break, never a shortcut between valid legs.
          finish();
        }
      }
      finish();
    }
    if (lines.isNotEmpty) traces[row['id']] = lines;
  }
  if (traces.isEmpty) return RiderAtlas(uncharted: input.$3);
  final borders = <String, List<RoadLine>>{};
  final bounds = <String, Rect>{};
  final visits = <AtlasPlace, Set<int>>{};
  final passList = (data['passes'] as List)
      .where((p) => envelope.contains((p[2], p[3]), .03))
      .toList();
  // The card is wider than the track envelope, especially for north-south
  // rides. Include neighbouring land so the map doesn't end at the last ride.
  final margin = math.max(
    1.0,
    math.max(
      envelope.right - envelope.left,
      (envelope.high - envelope.low) * 2.5,
    ),
  );
  List<_Region> regions(String key) => (data[key] as List)
      .cast<List>()
      .map(_Region.new)
      .where((r) => envelope.touches(r.box, margin))
      .toList();
  final departments = regions('departments');
  final countries = regions('countries');
  for (final area in [...departments, ...countries]) {
    if (area.name == 'France') continue;
    (borders[area.name] ??= []).addAll(area.paths);
    final box = area.box;
    final rect = Rect.fromLTRB(box.left, box.low, box.right, box.high);
    bounds[area.name] = bounds[area.name]?.expandToInclude(rect) ?? rect;
  }
  for (final entry in traces.entries) {
    void visit(PlaceKind kind, String name, [RoadPoint? point]) {
      (visits[(kind: kind, name: name, point: point)] ??= {}).add(entry.key);
    }

    for (final line in entry.value) {
      final box = _Box();
      line.forEach(box.include);
      for (final raw in passList) {
        final p = (raw[2] as double, raw[3] as double);
        if (box.contains(p, .03) && nearPass(line, p)) {
          visit(PlaceKind.pass, raw[1], p);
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
          visit(PlaceKind.department, area.name);
          visit(PlaceKind.country, 'France');
        }
      }
      for (final area in foreign) {
        var hits = 0;
        for (var i = 0; i < line.length; i++) {
          if (!inFrance[i] && area.contains(line[i]) && ++hits >= 2) {
            visit(PlaceKind.country, area.name);
            break;
          }
        }
      }
    }
  }
  return RiderAtlas(
    traces: traces,
    regions: borders,
    regionBounds: bounds,
    uncharted: input.$3 - traces.length,
    visits: visits,
  );
}
