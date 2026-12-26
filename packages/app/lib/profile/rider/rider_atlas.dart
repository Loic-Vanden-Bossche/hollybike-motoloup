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
  // Mercator coordinates prepared in the worker for the national map.
  // Detail views and visit detection still use the original rings.
  final Map<String, List<List<Offset>>> overview;
  final Map<String, Rect> regionBounds;
  final Map<String, int> departmentTones;
  // Full atlas for panning in MapLibre. Each row keeps the original delta
  // rings, with a label point only on the main polygon of each department.
  final String departmentPolygons;
  // A pass can occur on several rides. Keep its actual coordinates and the
  // recording IDs together, even for personal rides that never leave the phone.
  final Map<AtlasPlace, Set<int>> visits;
  // Derived from the summit coordinates, not from the other areas on the ride.
  final Map<AtlasPlace, String> passAreas;
  final int uncharted;

  const RiderAtlas({
    this.traces = const {},
    this.visits = const {},
    this.passAreas = const {},
    this.regions = const {},
    this.overview = const {},
    this.regionBounds = const {},
    this.departmentTones = const {},
    this.departmentPolygons = '[]',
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
    final filtered = {
      for (final entry in visits.entries)
        if (entry.value.any(selected.containsKey))
          entry.key: entry.value.intersection(ids),
    };
    return RiderAtlas(
      traces: selected,
      regions: regions,
      passAreas: {for (final place in filtered.keys) place: ?passAreas[place]},
      overview: overview,
      regionBounds: regionBounds,
      departmentTones: departmentTones,
      departmentPolygons: departmentPolygons,
      visits: filtered,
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

double mercatorNorth(double lat) =>
    math.log(
      math.tan(math.pi / 4 + lat.clamp(-85.051129, 85.051129) * math.pi / 360),
    ) *
    180 /
    math.pi;

// Simplify projected boundaries in the atlas worker. At 90 logical pixels
// per degree the error is bounded by half a pixel. Keep small islands intact.
List<Offset> _overview(RoadLine ring) {
  final points = [for (final p in ring) Offset(p.$1, mercatorNorth(p.$2))];
  if (points.length <= 4) return points;
  final result = <Offset>[points.first];
  void simplify(int first, int last) {
    final a = points[first], b = points[last];
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    final length = dx * dx + dy * dy;
    var limit = .0055 * .0055, split = -1;
    for (int i = first + 1; i < last; i++) {
      final x = points[i].dx - a.dx, y = points[i].dy - a.dy;
      final t = length == 0
          ? 0.0
          : ((x * dx + y * dy) / length).clamp(0.0, 1.0);
      final u = x - t * dx, v = y - t * dy;
      final distance = u * u + v * v;
      if (distance > limit) {
        limit = distance;
        split = i;
      }
    }
    if (split < 0) {
      result.add(b);
    } else {
      simplify(first, split);
      simplify(split, last);
    }
  }

  simplify(0, points.length - 1);
  return result.length < 4 ? points : result;
}

class _Box {
  double left = double.infinity, right = double.negativeInfinity;
  double low = double.infinity, high = double.negativeInfinity;

  double get area => (right - left) * (high - low);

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

  // Check only edges whose latitude range intersects the sample's strip.
  // Build this index lazily for polygons that actually receive GPS samples.
  static const _bands = 64;
  int _band(double y) => box.high == box.low
      ? 0
      : ((y - box.low) * _bands / (box.high - box.low)).floor().clamp(
          0,
          _bands - 1,
        );
  late final _edges = () {
    final rows = List.generate(_bands, (_) => <RoadPoint>[]);
    for (final path in paths) {
      var a = path.last;
      for (final b in path) {
        final low = _band(math.min(a.$2, b.$2));
        final high = _band(math.max(a.$2, b.$2));
        for (int i = low; i <= high; i++) {
          rows[i]
            ..add(a)
            ..add(b);
        }
        a = b;
      }
    }
    return rows;
  }();

  bool contains(RoadPoint p) {
    if (!box.contains(p)) return false;
    var inside = false;
    final row = _edges[_band(p.$2)];
    for (int i = 0; i < row.length; i += 2) {
      final a = row[i], b = row[i + 1];
      if ((a.$2 > p.$2) != (b.$2 > p.$2) &&
          p.$1 < (b.$1 - a.$1) * (p.$2 - a.$2) / (b.$2 - a.$2) + a.$1) {
        inside = !inside;
      }
    }
    return inside;
  }

  List<double> get label {
    final x = (box.left + box.right) / 2, y = (box.low + box.high) / 2;

    // A concave coast or an enclave may exclude the centre. Use the
    // widest interior span through this latitude, respecting holes.
    final cuts = <double>[];
    for (final path in paths) {
      var a = path.last;
      for (final b in path) {
        if ((a.$2 > y) != (b.$2 > y)) {
          cuts.add(a.$1 + (b.$1 - a.$1) * (y - a.$2) / (b.$2 - a.$2));
        }
        a = b;
      }
    }
    if (cuts.where((cut) => cut > x).length.isOdd) return [x, y];
    cuts.sort();
    var width = 0.0, center = x;
    for (int i = 1; i < cuts.length; i += 2) {
      if (cuts[i] - cuts[i - 1] > width) {
        width = cuts[i] - cuts[i - 1];
        center = (cuts[i] + cuts[i - 1]) / 2;
      }
    }
    return [center, y];
  }
}

Map<String, int> _departmentTones(List<_Region> areas) {
  // Overlapping bounds include every shared border without indexing all
  // 75k vertices. Islands and enclaves share their department's colour.
  final neighbours = <String, Set<String>>{
    for (final area in areas) area.name: {},
  };
  for (final a in areas) {
    for (final b in areas) {
      if (a.name != b.name && a.box.touches(b.box)) {
        neighbours[a.name]!.add(b.name);
      }
    }
  }
  final available = {
    for (final name in neighbours.keys) name: {0, 1, 2, 3, 4},
  };
  final counts = List.filled(5, 0);
  final tones = <String, int>{};
  while (available.isNotEmpty) {
    // Colour the most constrained department first, balancing the palette.
    final name = available.keys.reduce((a, b) {
      final diff = available[a]!.length - available[b]!.length;
      if (diff != 0) return diff < 0 ? a : b;
      return neighbours[a]!.length >= neighbours[b]!.length ? a : b;
    });
    final choices = available.remove(name)!;
    final tone = choices.isEmpty
        ? 0
        : choices.reduce((a, b) => counts[a] <= counts[b] ? a : b);
    tones[name] = tone;
    counts[tone]++;
    for (final other in neighbours[name]!) {
      available[other]?.remove(tone);
    }
  }
  return tones;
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
  // Resolve colours and label positions once in the worker, independently
  // of the current rides. Only local geometry is needed by the Dart painter.
  final rows = (data['departments'] as List).cast<List>();
  final all = rows.map(_Region.new).toList();
  final tones = _departmentTones(all);
  final main = <String, _Region>{};
  for (final area in all) {
    if (area.box.area > (main[area.name]?.box.area ?? -1)) {
      main[area.name] = area;
    }
  }
  final polygons = jsonEncode([
    for (final (i, area) in all.indexed)
      [...rows[i], if (main[area.name] == area) area.label],
  ]);
  bool local(_Region r) => envelope.touches(r.box, margin);
  final departments = all.where(local).toList();
  final countries = (data['countries'] as List)
      .cast<List>()
      .map(_Region.new)
      .where(local)
      .toList();
  for (final area in departments.followedBy(countries)) {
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
  final passAreas = <AtlasPlace, String>{};
  for (final pass in visits.keys) {
    final point = pass.point;
    if (point == null || pass.kind != PlaceKind.pass) continue;
    for (final area in departments.followedBy(countries)) {
      if (area.contains(point)) {
        passAreas[pass] = area.name;
        break;
      }
    }
  }
  return RiderAtlas(
    traces: traces,
    passAreas: passAreas,
    regions: borders,
    overview: {
      // A local recording never needs a national overview.
      if (margin > 1)
        for (final entry in borders.entries)
          entry.key: entry.value.map(_overview).toList(),
    },
    regionBounds: bounds,
    departmentTones: tones,
    departmentPolygons: polygons,
    uncharted: input.$3 - traces.length,
    visits: visits,
  );
}
