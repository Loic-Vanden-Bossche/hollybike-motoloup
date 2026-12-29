import 'dart:math' as math;

import '../../journey/navigation/guide_route.dart';

// Each bit is one allowed road user. Unknown legal conditions, closed roads,
// ferries and unmodelled crossings never become implicit straight-line links.
const _moto = 1, _road = 2, _leisure = 4, _hybrid = 8, _gravel = 16, _mtb = 32;
const _bikes = _road | _leisure | _hybrid | _gravel | _mtb;

int _activity(String name) => switch (name) {
  'moto' => _moto,
  'road' => _road,
  'leisure' => _leisure,
  'hybrid' => _hybrid,
  'gravel' => _gravel,
  'mtb' => _mtb,
  _ => 0,
};

const _allowed = {'yes', 'permissive', 'designated', 'official'};
const _asphalt = {
  'asphalt',
  'concrete',
  'concrete:plates',
  'paved',
  'paving_stones',
};
const _through = {
  'trunk',
  'trunk_link',
  'primary',
  'primary_link',
  'secondary',
  'secondary_link',
  'tertiary',
  'tertiary_link',
  'residential',
  'living_street',
  'unclassified',
  'service',
};

int _access(Map tags, {bool node = false}) {
  if (tags['area'] == 'yes' ||
      tags['construction'] != null ||
      tags['ford'] != null ||
      tags['highway'] == 'ford' ||
      tags['smoothness'] == 'impassable' ||
      tags['seasonal'] == 'yes' ||
      tags.keys.any((key) => key.toString().contains('conditional'))) {
    return 0;
  }
  final motor =
      tags['motorcycle'] ??
      tags['motor_vehicle'] ??
      tags['vehicle'] ??
      tags['access'];
  final bike = tags['bicycle'] ?? tags['vehicle'] ?? tags['access'];
  final barrier = tags['barrier'];
  final highway = tags['highway'];
  final paved = _asphalt.contains(tags['surface']);
  final road = _through.contains(highway) && tags['service'] != 'driveway';
  final motorway = highway == 'motorway' || highway == 'motorway_link';
  var mask = 0;
  if ((node ||
          road ||
          motorway ||
          highway == 'track' && _allowed.contains(motor)) &&
      (motor == null || _allowed.contains(motor)) &&
      (barrier == null || _allowed.contains(motor)) &&
      (tags['surface'] == null || paved)) {
    mask |= _moto;
  }
  if (motorway ||
      tags['motorroad'] == 'yes' ||
      bike != null && !_allowed.contains(bike) ||
      barrier != null &&
          !{'bollard', 'cycle_barrier'}.contains(barrier) &&
          !_allowed.contains(bike)) {
    return mask;
  }
  if (node) return mask | _bikes;
  if (highway == 'steps' ||
      highway == 'bridleway' ||
      (highway == 'trunk' || highway == 'trunk_link') &&
          !_allowed.contains(bike)) {
    return mask;
  }
  final trail = highway == 'track' || highway == 'path';
  final dedicated = highway == 'cycleway';
  if (!road && !trail && !dedicated && !_allowed.contains(bike)) return mask;
  if (highway == 'path' &&
      !_allowed.contains(bike) &&
      !tags.containsKey('mtb:scale')) {
    return mask;
  }
  if (road &&
          !{
            'primary',
            'primary_link',
            'secondary',
            'secondary_link',
            'trunk',
            'trunk_link',
          }.contains(highway) ||
      dedicated ||
      _allowed.contains(bike)) {
    if (paved || !trail && tags['surface'] == null) mask |= _leisure;
  }
  if (paved || !trail && tags['surface'] == null) {
    return mask | (_bikes & ~_leisure);
  }
  if (tags['mtb:scale'] != null && !{'0', '1'}.contains(tags['mtb:scale'])) {
    return mask;
  }
  if (tags['surface'] == 'compacted' || tags['surface'] == 'fine_gravel') {
    mask |= _hybrid;
  }
  if (!{'mud', 'sand', 'rock'}.contains(tags['surface']) &&
      !{'grade4', 'grade5'}.contains(tags['tracktype']) &&
      tags['mtb:scale'] != '1') {
    mask |= _gravel;
  }
  return mask | _mtb;
}

int _direction(Map tags, bool reverse, int mask) {
  int allow(Object? value, int modes) => switch (value) {
    'yes' || 'true' || '1' => reverse ? 0 : modes,
    '-1' || 'reverse' => reverse ? modes : 0,
    'no' || 'false' || '0' || null => modes,
    _ => 0,
  };
  final rule =
      tags['oneway'] ??
      (tags['junction'] == 'roundabout' || tags['highway'] == 'motorway'
          ? 'yes'
          : null);
  final suffix = reverse ? 'backward' : 'forward';
  final vehicle = tags['vehicle:$suffix'] ?? tags['access:$suffix'];
  final motor =
      tags['motorcycle:$suffix'] ?? tags['motor_vehicle:$suffix'] ?? vehicle;
  final bike = tags['bicycle:$suffix'] ?? vehicle;
  return (motor != null && !_allowed.contains(motor)
          ? 0
          : allow(
              tags['oneway:motorcycle'] ?? tags['oneway:motor_vehicle'] ?? rule,
              mask & _moto,
            )) |
      (bike != null && !_allowed.contains(bike)
          ? 0
          : allow(tags['oneway:bicycle'] ?? rule, mask & _bikes));
}

/// Compact an Overpass 'out body' response before writing to private storage.
/// Retain immutable OSM identities across tile seams, never connect coincident
/// coordinates (a bridge and the path underneath may share the same position).
Map<String, dynamic> compactRoads(Map response) {
  final elements = response['elements'];
  if (response['remark'] != null ||
      elements is! List ||
      elements.length > 150000) {
    throw const FormatException('Données routières incomplètes.');
  }
  final nodes = <List>[], ways = <List>[], turns = <List>[];
  for (final Map obj in elements) {
    final id = obj['id'] as int;
    final tags = (obj['tags'] as Map?) ?? const {};
    switch (obj['type']) {
      case 'node':
        final point = Location.read([obj['lon'], obj['lat']]);
        nodes.add([id, point.x, point.y, _access(tags, node: true)]);
      case 'way':
        final access = _access(tags);
        final refs = obj['nodes'] as List;
        if (access == 0 || refs.length < 2) continue;
        final road = tags['highway'];
        final fast = {
          'motorway',
          'motorway_link',
          'trunk',
          'trunk_link',
        }.contains(road);
        final speed = switch (road) {
          'motorway' => 105,
          'trunk' || 'primary' => 70,
          'secondary' || 'tertiary' => 55,
          'service' || 'living_street' => 15,
          _ => 30,
        };
        final limit = int.tryParse(tags['maxspeed']?.toString() ?? '');
        final name = (tags['name'] ?? tags['ref'] ?? '').toString();
        ways.add([
          id,
          refs,
          _direction(tags, false, access),
          _direction(tags, true, access),
          fast,
          tags['toll'] == 'yes',
          tags['junction'] == 'roundabout',
          name.length <= 90 ? name : '',
          limit == null || limit <= 0 ? speed : math.min(speed, limit),
        ]);
      case 'relation':
        if (tags['type'] != 'restriction') continue;
        final members = (obj['members'] as List).cast<Map>();
        final from = members.where(
          (m) => m['role'] == 'from' && m['type'] == 'way',
        );
        final via = members.where((m) => m['role'] == 'via').toList();
        final to = members.where(
          (m) => m['role'] == 'to' && m['type'] == 'way',
        );
        final except = (tags['except'] ?? '')
            .toString()
            .split(';')
            .map((e) => e.trim())
            .toSet();
        final conditional = tags.keys.any(
          (k) => k.toString().contains('conditional'),
        );
        for (final mode in [_moto, _bikes]) {
          final motor = mode == _moto;
          if (except.contains(motor ? 'motorcycle' : 'bicycle') ||
              motor && except.contains('motor_vehicle')) {
            continue;
          }
          final rule =
              tags[motor ? 'restriction:motorcycle' : 'restriction:bicycle'] ??
              (motor ? tags['restriction:motor_vehicle'] : null) ??
              tags['restriction'];
          if (rule == null && !conditional) continue;
          for (final a in from) {
            // A multi-way restriction needs a full history of the via ways.
            // For mandatory turns reject every exit on this approach, not
            // just entry to the required way (which would invert the rule).
            if (via.length != 1 || via.first['type'] != 'node' || to.isEmpty) {
              final first = via.where((m) => m['type'] == 'way').firstOrNull;
              final allExits =
                  conditional || rule.toString().startsWith('only_');
              turns.add([
                a['ref'],
                null,
                allExits ? null : first?['ref'],
                false,
                mode,
                false,
                if (allExits) first?['ref'],
              ]);
            } else if (conditional) {
              turns.add([a['ref'], via.first['ref'], null, false, mode, false]);
            } else {
              for (final b in to) {
                turns.add([
                  a['ref'],
                  via.first['ref'],
                  b['ref'],
                  rule.toString().startsWith('only_'),
                  mode,
                  rule == 'no_u_turn' && a['ref'] == b['ref'],
                ]);
              }
            }
          }
        }
    }
  }
  return {
    'nodes': nodes,
    'ways': ways,
    'turns': turns,
    'date': DateTime.tryParse(
      response['osm3s']?['timestamp_osm_base']?.toString() ?? '',
    )?.millisecondsSinceEpoch,
  };
}

class _Vertex {
  final int id, access;
  final Location point;
  final roads = <_Edge>[];
  _Vertex(this.id, this.point, this.access);
  bool get junction => roads.length >= 3;
}

class _Road {
  final int id, forward, backward, kph;
  final bool fast, toll, circle;
  final String name;
  _Road(List row)
    : id = row[0],
      forward = row[2],
      backward = row[3],
      fast = row[4],
      toll = row[5],
      circle = row[6],
      name = row[7],
      kph = row[8];
}

class _Edge {
  final _Vertex from, to;
  final _Road road;
  final int access;
  final double length;
  late final _Edge reverse;
  _Edge(this.from, this.to, this.road, this.access, this.length);
  String get key =>
      '${road.id}/${math.min(from.id, to.id)}/${math.max(from.id, to.id)}';
}

class RoadSection {
  final String name;
  final List<Location> path;
  final Set<String> keys;
  final double start, end;
  RoadSection(this.name, this.path, this.keys, this.start, this.end);
}

class RoadPath {
  final List<Location> path;
  final List<Map<String, Object>> turns;
  final int seconds;
  final double meters;
  RoadPath(this.path, this.turns, this.seconds, this.meters);
  GuideRoute guide(GuideRoute plan, {bool merge = true}) {
    double at = 0;
    final points = <List<double>>[];
    for (final (i, p) in path.indexed) {
      if (i != 0) at += path[i - 1].distance(p);
      points.add([p.x, p.y, at]);
    }
    return GuideRoute.read({
      'points': points,
      'activity': plan.activity,
      'kph': plan.kph,
      'navigation': {
        'marks': turns,
        'avoidHighways': plan.avoidHighways,
        'avoidTolls': plan.avoidTolls,
      },
    }, connector: merge);
  }

  RoadPath then(RoadPath next) {
    if (path.last.distance(next.path.first) > .05) {
      throw const FormatException('Liaison discontinue');
    }
    return RoadPath(
      [...path, ...next.path.skip(1)],
      [
        ...turns,
        {'at': meters, 'road': ''},
        for (final mark in next.turns)
          {...mark, 'at': (mark['at'] as double) + meters},
      ],
      seconds + next.seconds,
      meters + next.meters,
    );
  }
}

typedef _Projection = ({_Edge edge, double t, double gap, Location point});
typedef _Visit = ({_Edge edge, double cost, _Edge? via});

class _Queue {
  final _list = <_Visit>[];
  void add(_Visit value) {
    var i = _list.length;
    _list.add(value);
    while (i > 0) {
      final j = (i - 1) ~/ 2;
      if (_list[j].cost <= value.cost) break;
      _list[i] = _list[j];
      i = j;
    }
    _list[i] = value;
  }

  bool get isNotEmpty => _list.isNotEmpty;
  _Visit take() {
    final first = _list.first;
    final last = _list.removeLast();
    if (_list.isNotEmpty) {
      var i = 0;
      while (i * 2 + 1 < _list.length) {
        var j = i * 2 + 1;
        if (j + 1 < _list.length && _list[j + 1].cost < _list[j].cost) j++;
        if (last.cost <= _list[j].cost) break;
        _list[i] = _list[j];
        i = j;
      }
      _list[i] = last;
    }
    return first;
  }
}

class RoadGraph {
  final _nodes = <int, _Vertex>{};
  final _index = <(int, int), List<_Edge>>{};
  final _rules = <int, List<List>>{};
  final _edges = <(int, int, int)>{};
  List<Location> get intersections => [
    for (final v in _nodes.values)
      if (v.junction) v.point,
  ];
  int get count => _edges.length;
  int get vertices => _nodes.length;
  void add(Map tile, {bool Function(Location)? within}) {
    for (final List row in tile['nodes']) {
      if (_nodes.containsKey(row[0])) continue;
      final p = Location.read(row.sublist(1));
      if (within == null || within(p)) {
        _nodes[row[0]] = _Vertex(row[0], p, row[3]);
      }
    }
    for (final List row in tile['ways']) {
      final road = _Road(row);
      final ids = row[1] as List;
      for (var i = 1; i < ids.length; i++) {
        final a = _nodes[ids[i - 1]], b = _nodes[ids[i]];
        if (a == null || b == null || a == b) continue;
        final d = a.point.distance(b.point);
        if (d < .1 || d > 3000 || !_edges.add((road.id, a.id, b.id))) continue;
        final mask = a.access & b.access;
        final edge = _Edge(a, b, road, road.forward & mask, d);
        final back = _Edge(b, a, road, road.backward & mask, d);
        edge.reverse = back;
        back.reverse = edge;
        a.roads.add(edge);
        b.roads.add(back);
        for (final tile in _bins(a.point, b.point)) {
          (_index[tile] ??= []).add(edge);
        }
      }
    }
    for (final List row in tile['turns']) {
      (_rules[row[0]] ??= []).add(row);
    }
    if (_nodes.length > 200000 || _edges.length > 220000) {
      throw const FormatException(
        'Zone trop dense. Réduisez la largeur ou choisissez une journée.',
      );
    }
  }

  Iterable<(int, int)> _bins(Location a, Location b) sync* {
    for (
      var x = (math.min(a.x, b.x) * 500).floor();
      x <= (math.max(a.x, b.x) * 500).floor();
      x++
    ) {
      for (
        var y = (math.min(a.y, b.y) * 500).floor();
        y <= (math.max(a.y, b.y) * 500).floor();
        y++
      ) {
        yield (x, y);
      }
    }
  }

  bool _turn(_Edge before, _Edge after, int activity) {
    if (before.reverse == after) return false;
    final rules = _rules[before.road.id];
    if (rules == null) return true;
    for (final r in rules) {
      if (r[1] != null && r[1] != after.from.id || r[4] & activity == 0) {
        continue;
      }
      if (r[5] == true && after.to != before.from) continue;
      if (r.length > 6 &&
          r[6] != null &&
          !after.from.roads.any((edge) => edge.road.id == r[6])) {
        continue;
      }
      final match = r[2] == null || r[2] == after.road.id;
      if (match != (r[3] as bool)) return false;
    }
    return true;
  }

  _Projection? _snap(Location p, {double limit = 16}) {
    final dx = limit / p.eastScale, dy = limit / 111195;
    _Projection? best;
    for (final bin in _bins(
      Location(p.x - dx, p.y - dy),
      Location(p.x + dx, p.y + dy),
    )) {
      for (final edge in _index[bin] ?? const <_Edge>[]) {
        final a = edge.from.point, b = edge.to.point;
        final vx = (b.x - a.x) * p.eastScale, vy = (b.y - a.y) * 111195;
        final t =
            (((p.x - a.x) * p.eastScale * vx + (p.y - a.y) * 111195 * vy) /
                    (vx * vx + vy * vy))
                .clamp(0.0, 1.0);
        final projected = a.to(b, t);
        final gap = p.distance(projected);
        if (gap <= limit && (best == null || gap < best.gap)) {
          best = (edge: edge, t: t, gap: gap, point: projected);
        }
      }
    }
    return best;
  }

  Location? approach(Location point, GuideRoute plan) {
    final dx = 500 / point.eastScale, dy = 500 / 111195;
    Location? best;
    var distance = 501.0;
    for (final bin in _bins(
      Location(point.x - dx, point.y - dy),
      Location(point.x + dx, point.y + dy),
    )) {
      for (final e in _index[bin] ?? const <_Edge>[]) {
        if (((e.access | e.reverse.access) & _activity(plan.activity)) == 0) {
          continue;
        }
        final p = e.from.point;
        final delta = point.distance(p);
        if (delta < distance && delta > 50 && plan.nearest(p).gap > 40) {
          best = p;
          distance = delta;
        }
      }
    }
    return best;
  }

  bool covers(Location p, String activity) {
    final snap = _snap(p);
    return snap != null &&
        ((snap.edge.access | snap.edge.reverse.access) & _activity(activity)) !=
            0;
  }

  /// Shortest travel time on directed edges. State is the incoming edge, not
  /// just a vertex, since a turn can be legal from one approach and forbidden
  /// from the next. Snap only the endpoints and never bridge disconnected roads.
  RoadPath? route(
    Location start,
    Location end,
    GuideRoute plan,
    Set<String> blocked, {
    double snap = 16,
  }) {
    final from = _snap(start, limit: snap), to = _snap(end, limit: snap);
    final mode = _activity(plan.activity);
    if (from == null || to == null || mode == 0) return null;
    bool permitted(_Edge e) =>
        (e.access & mode) != 0 &&
        (!plan.avoidTolls || !e.road.toll) &&
        (!plan.avoidHighways || !e.road.fast) &&
        (blocked.isEmpty || !blocked.contains(e.key));
    double seconds(_Edge edge, double length) =>
        length * 3.6 / (plan.cycling ? plan.kph : edge.road.kph);
    final q = _Queue();
    final known = <_Edge, _Visit>{};
    void offer(_Edge edge, double fraction, _Edge? via) {
      if (!permitted(edge) || via != null && !_turn(via, edge, mode)) return;
      final t =
          (via == null ? 0.0 : known[via]!.cost) +
          seconds(edge, edge.length * fraction);
      if ((known[edge]?.cost ?? double.infinity) <= t) return;
      final visit = (edge: edge, cost: t, via: via);
      known[edge] = visit;
      q.add(visit);
    }

    final startNode = from.t <= .00001
        ? from.edge.from
        : from.t >= .99999
        ? from.edge.to
        : null;
    final endNode = to.t <= .00001
        ? to.edge.from
        : to.t >= .99999
        ? to.edge.to
        : null;
    if (startNode != null) {
      for (final e in startNode.roads) {
        offer(e, 1, null);
      }
    } else {
      offer(from.edge, 1 - from.t, null);
      offer(from.edge.reverse, from.t, null);
    }
    _Edge? last;
    var minimum = double.infinity;
    while (q.isNotEmpty) {
      final v = q.take();
      if (known[v.edge] != v) continue;
      final edge = v.edge;
      if (v.cost > minimum + seconds(edge, edge.length)) continue;
      final forward = edge == to.edge, reverse = edge == to.edge.reverse;
      if (endNode != null && edge.to == endNode ||
          endNode == null && (forward || reverse)) {
        final extra = endNode != null
            ? 0.0
            : seconds(edge, edge.length * (forward ? 1 - to.t : to.t));
        final time = v.cost - extra;
        if (time > 0 && time < minimum) {
          minimum = time;
          last = edge;
        }
      }
      if (v.cost >= minimum) continue;
      for (final out in edge.to.roads) {
        offer(out, 1, edge);
      }
    }
    if (last == null || !minimum.isFinite) return null;
    final reverse = <_Edge>[];
    for (_Edge? e = last; e != null; e = known[e]?.via) {
      reverse.add(e);
    }
    final points = [from.point];
    final turns = <Map<String, Object>>[];
    double d = 0;
    _Edge? prev;
    for (final edge in reverse.reversed) {
      if (prev != null &&
          (prev.road.id != edge.road.id || edge.from.junction)) {
        turns.add({
          'at': d,
          'road': edge.road.name,
          'circle': edge.road.circle,
        });
      }
      final point = edge == last ? to.point : edge.to.point;
      final length = points.last.distance(point);
      if (length > .01) {
        d += length;
        points.add(point);
      }
      prev = edge;
    }
    if (d < 1 || d > 100000 || points.length > 30000) return null;
    return RoadPath(points, turns, minimum.ceil(), d);
  }

  // Follow the reference line rather than a freehand chord between turns.
  List<RoadSection> sections(GuideRoute plan, double at) {
    final sections = <RoadSection>[];
    final edges = <_Edge>[];
    var start = at;
    for (
      double d = at;
      d < plan.length && d < at + 15000 && sections.length < 12;
      d += 8
    ) {
      final edge = _snap(plan.point(d))?.edge;
      if (edge == null) {
        edges.clear();
        continue;
      }
      final directed =
          turnDelta(
                edge.from.point.heading(edge.to.point),
                plan.point(d).heading(plan.point(d + 5)),
              ).abs() <
              90
          ? edge
          : edge.reverse;
      if (edges.isNotEmpty && edges.last == directed) continue;
      if (edges.isNotEmpty && edges.last.to != directed.from) edges.clear();
      if (edges.isEmpty) {
        if (!directed.from.junction) continue;
        start = d;
      }
      edges.add(directed);
      if (!directed.to.junction) continue;
      final end = plan
          .nearest(directed.to.point, near: d, window: directed.length + 20)
          .at;
      if (end - start > 15) {
        sections.add(
          RoadSection(
            edges.first.road.name,
            [edges.first.from.point, for (final e in edges) e.to.point],
            {for (final e in edges) e.key},
            start,
            end,
          ),
        );
      }
      edges.clear();
      d = math.max(d, end);
    }
    return sections;
  }
}
