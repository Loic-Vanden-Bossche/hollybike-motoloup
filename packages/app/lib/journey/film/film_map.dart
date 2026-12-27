import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:hollybike/offline/tiles.dart' show tileHost;
import 'package:vector_tile/vector_tile.dart'
    show VectorTile, VectorTileGeomType;

import 'film_path.dart';

/// All geometry uses the film's local Mercator frame. Only building heights
/// and bases remain in metres above the ground.
class FilmMap {
  final List<FilmRoad> roads;
  final List<FilmDistrict> districts;
  const FilmMap(this.roads, this.districts);
}

class FilmDistrict {
  final Offset center;
  final List<FilmRoad> roads;
  final List<FilmBuilding> buildings;
  const FilmDistrict(this.center, this.roads, this.buildings);
}

class FilmRoad {
  final List<Offset> points;
  final bool major;
  const FilmRoad(this.points, this.major);
}

class FilmBuilding {
  final List<Offset> ring;
  final double height, base;
  const FilmBuilding(this.ring, this.height, this.base);
}

typedef _Tile = ({int z, int x, int y});
const _detail = 14;
const _radius = 750.0;

Iterable<_Tile> _cover(Rect bounds, int z) sync* {
  final n = 1 << z;
  int index(double v) => (v * n).floor().clamp(0, n - 1);
  for (var y = index(bounds.top); y <= index(bounds.bottom); y++) {
    for (var x = index(bounds.left); x <= index(bounds.right); x++) {
      yield (z: z, x: x, y: y);
    }
  }
}

Set<_Tile> _tiles(FilmPath path, List<Offset> ends) {
  var bounds = Rect.fromPoints(ends.first, ends.last);
  for (final leg in path.legs) {
    for (final p in leg) {
      bounds = bounds.expandToInclude(Rect.fromPoints(p.xy, p.xy));
    }
  }
  // Request both town centres before optional neighbouring tiles.
  final tiles = <_Tile>{
    for (final p in ends) ..._cover(Rect.fromPoints(p, p), _detail),
  };
  // Keep the entire itinerary even on long trips, with at most nine tiles.
  for (var z = 11; z >= 0; z--) {
    final region = _cover(bounds.inflate(.1 / (1 << z)), z).take(10).toList();
    if (region.length <= 9) {
      tiles.addAll(region);
      break;
    }
  }
  // A diameter smaller than one tile touches at most four neighbours.
  final radius = math.min(
    _radius * path.span / path.meters,
    .49 / (1 << _detail),
  );
  for (final p in ends) {
    tiles.addAll(_cover(Rect.fromCircle(center: p, radius: radius), _detail));
  }
  return tiles;
}

/// Only public integer tile addresses for the planned route leave the app.
/// A recording-only film never needs a map request.
Future<FilmMap?> loadFilmMap(
  FilmPath path,
  Future<Uint8List> Function(String) download,
) async {
  if (path.legs.isEmpty) return null;
  try {
    final source = await download('https://$tileHost/planet')
        .timeout(const Duration(seconds: 4));
    if (source.length > 300000) return null;
    final template = jsonDecode(utf8.decode(source))['tiles'][0] as String;
    if (!RegExp(
      r'^https://tiles\.openfreemap\.org/planet/[\w-][\w.-]*/\{z\}/\{x\}/\{y\}\.pbf$',
    ).hasMatch(template)) {
      return null;
    }
    final ends = [path.legs.first.first.xy, path.legs.last.last.xy];
    final keys = _tiles(path, ends).toList();
    final data = <_Tile, Uint8List>{};
    var next = 0;
    final timer = Stopwatch()..start();
    Future<void> worker() async {
      while (next < keys.length && timer.elapsed.inSeconds < 8) {
        final tile = keys[next++];
        final url = template.replaceFirst(
          '{z}/{x}/{y}',
          '${tile.z}/${tile.x}/${tile.y}',
        );
        try {
          final bytes = await download(url).timeout(const Duration(seconds: 4));
          if (bytes.isNotEmpty && bytes.length <= 1500000) data[tile] = bytes;
        } catch (_) {
          // Other tiles can still contribute to a partially connected film.
        }
      }
    }

    await Future.wait(List.generate(3, (_) => worker()));
    if (data.isEmpty) return null;
    // Keep decode order deterministic regardless of network completion order.
    return await compute(_decode, (
      path,
      ends,
      {
        for (final k in keys)
          if (data.containsKey(k)) k: data[k]!,
      },
    ));
  } catch (_) {
    return null;
  }
}

FilmMap? _decode((FilmPath, List<Offset>, Map<_Tile, Uint8List>) input) {
  final (path, ends, data) = input;
  final roads = <FilmRoad>[];
  final districts = [for (final p in ends) FilmDistrict(path.local(p), [], [])];
  final seen = <Object>{};
  final radius = _radius / path.meters;
  final areas = [
    for (final d in districts)
      Rect.fromCircle(center: d.center, radius: radius),
  ];
  for (final entry in data.entries) {
    final key = entry.key;
    final detail = key.z == _detail;
    final n = 1 << key.z;
    try {
      final tile = VectorTile.fromBytes(bytes: entry.value);
      var vertices = 0;
      for (final layer in tile.layers) {
        final building = detail && layer.name == 'building';
        if (!building && layer.name != 'transportation') continue;
        if (layer.extent <= 0) continue;
        Offset point(List<int> p) {
          if (++vertices > 65000) throw const FormatException();
          return path.local(
            Offset(
              (key.x + p[0] / layer.extent) / n,
              (key.y + p[1] / layer.extent) / n,
            ),
          );
        }

        for (final feature in layer.features) {
          final props = feature.decodeProperties();
          if (!building) {
            if (feature.type != VectorTileGeomType.LINESTRING ||
                props['brunnel']?.stringValue == 'tunnel') {
              continue;
            }
            final major = switch (props['class']?.stringValue) {
              'motorway' || 'trunk' || 'primary' || 'secondary' => true,
              'tertiary' => false,
              'minor' ||
              'residential' ||
              'service' ||
              'living_street' when detail => false,
              _ => null,
            };
            if (major == null) continue;
            for (final line in feature.decodeLineString()) {
              if (line.length < 2) continue;
              final road = FilmRoad(line.map(point).toList(), major);
              if (detail) {
                var bounds = Rect.fromPoints(
                  road.points.first,
                  road.points.last,
                );
                for (final p in road.points) {
                  bounds = bounds.expandToInclude(Rect.fromPoints(p, p));
                }
                for (final (i, area) in areas.indexed) {
                  if (bounds.overlaps(area)) {
                    districts[i].roads.add(road);
                  }
                }
              } else {
                roads.add(road);
              }
            }
            continue;
          }
          final hidden = props['hide_3d']?.value.toString();
          if (feature.type != VectorTileGeomType.POLYGON ||
              hidden == 'true' ||
              hidden == '1') {
            continue;
          }
          double metres(String name) {
            final v = double.tryParse(props[name]?.value.toString() ?? '');
            return v != null && v.isFinite ? v.clamp(0.0, 1000.0) : 0;
          }

          final height = metres('render_height');
          final base = metres('render_min_height');
          if (height <= base) continue;
          for (final (index, polygon) in feature.decodePolygon().indexed) {
            // The first ring is the footprint. Holes are not separate towers.
            if (polygon.isEmpty ||
                polygon.first.length < 3 ||
                polygon.first.length > 256) {
              continue;
            }
            final ring = polygon.first.map(point).toList();
            final center =
                ring.reduce((a, b) => a + b) / ring.length.toDouble();
            final district =
                (center - districts.first.center).distanceSquared <=
                    (center - districts.last.center).distanceSquared
                ? districts.first
                : districts.last;
            if ((center - district.center).distance > radius) continue;
            // Tile buffers repeat footprints at seams. Keep a single instance
            // across neighbours and overlapping departure/arrival views.
            final id = feature.id.isZero
                ? (center, height, base)
                : (feature.id, index);
            if (seen.add(id)) {
              district.buildings.add(FilmBuilding(ring, height, base));
            }
          }
        }
      }
    } catch (_) {
      // Ignore a malformed or excessively complex tile without losing its neighbours.
    }
  }
  if (roads.isEmpty &&
      districts.every((d) => d.roads.isEmpty && d.buildings.isEmpty)) {
    return null;
  }
  // Dense cities should not dominate the paint time of every film frame.
  void trimRoads(List<FilmRoad> lines, Offset center, int limit) {
    if (lines.length > limit) {
      double distance(FilmRoad r) => (r.points.first - center).distanceSquared;
      lines.sort(
        (a, b) => a.major == b.major
            ? distance(a).compareTo(distance(b))
            : a.major
            ? -1
            : 1,
      );
      lines.length = limit;
    }
  }

  trimRoads(roads, Offset.zero, 1200);
  for (final d in districts) {
    trimRoads(d.roads, d.center, 500);
    if (d.buildings.length > 800) {
      double distance(FilmBuilding b) =>
          (b.ring.first - d.center).distanceSquared;
      d.buildings.sort((a, b) => distance(a).compareTo(distance(b)));
      d.buildings.length = 800;
    }
  }
  return FilmMap(roads, districts);
}
