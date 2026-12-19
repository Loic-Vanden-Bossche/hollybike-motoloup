import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import 'film_path.dart';

typedef Tile = ({int z, int x, int y});

/// Only use coarse tiles around the *planned* itinerary. Never send a rider
/// track or photo position to a third party to obtain relief.
List<Tile> terrainTiles(FilmPath path) {
  if (path.legs.isEmpty) return [];
  final z = (math.log(.62 / path.span) / math.ln2).floor().clamp(0, 13);
  final n = 1 << z;
  int tile(double v) => (v * n).floor().clamp(0, n - 1);
  final r = 1.5 * path.span;
  return [
    for (var y = tile(path.center.dy - r); y <= tile(path.center.dy + r); y++)
      for (var x = tile(path.center.dx - r); x <= tile(path.center.dx + r); x++)
        (z: z, x: x, y: y),
  ];
}

const _grid = 144;
const _n = _grid + 1;

class FilmTerrain {
  final Float32List heights;
  final Int32List colors;
  final Uint16List indices;
  FilmTerrain(this.heights, this.colors, this.indices);

  double height(Offset p) {
    final x = ((p.dx + 1.5) * _grid / 3).clamp(0.0, _grid - .001);
    final y = ((p.dy + 1.5) * _grid / 3).clamp(0.0, _grid - .001);
    final i = y.floor() * _n + x.floor();
    final dx = x - x.floor();
    final dy = y - y.floor();
    double row(int j) => heights[j] * (1 - dx) + heights[j + 1] * dx;
    return row(i) * (1 - dy) + row(i + _n) * dy;
  }

  /// Perspective-correct camera on an elevation mesh, painted back to front.
  void draw(Canvas canvas, Offset Function(Offset, double) project) {
    final vertices = Float32List(heights.length * 2);
    for (var i = 0; i < heights.length; i++) {
      final xy = Offset(
        (i % _n) * 3 / _grid - 1.5,
        (i ~/ _n) * 3 / _grid - 1.5,
      );
      final v = project(xy, heights[i]);
      vertices[2 * i] = v.dx;
      vertices[2 * i + 1] = v.dy;
    }
    final mesh = Vertices.raw(
      VertexMode.triangles,
      vertices,
      colors: colors,
      indices: indices,
    );
    canvas.drawVertices(mesh, BlendMode.dst, Paint());
    mesh.dispose();
  }
}

FilmTerrain buildTerrain((FilmPath, Map<Tile, Uint8List>) input) {
  final (path, data) = input;
  final tiles = data.map((k, v) => MapEntry(k, img.decodePng(v)!));
  final n = 1 << data.keys.first.z;
  final h = Float32List(_n * _n);
  final colors = Int32List(h.length);
  final indices = Uint16List(6 * _grid * _grid);
  var low = double.infinity;
  var high = double.negativeInfinity;
  for (var i = 0; i < h.length; i++) {
    final x = (path.center.dx + path.span * ((i % _n) * 3 / _grid - 1.5)) * n;
    final y = (path.center.dy + path.span * ((i ~/ _n) * 3 / _grid - 1.5)) * n;
    final tile = tiles[(z: data.keys.first.z, x: x.floor(), y: y.floor())]!;
    final p = tile.getPixel((x * 256).floor() % 256, (y * 256).floor() % 256);
    h[i] = p.r * 256 + p.g + p.b / 256 - 32768;
    low = math.min(low, h[i]);
    high = math.max(high, h[i]);
  }
  final relief = math.max(1.0, high - low);
  var cursor = 0;
  for (var y = 0; y < _n; y++) {
    for (var x = 0; x < _n; x++) {
      final i = y * _n + x;
      if (x < _grid && y < _grid) {
        for (final v in [i, i + _n, i + 1, i + 1, i + _n, i + _n + 1]) {
          indices[cursor++] = v;
        }
      }
      final dx = h[i + (x < _grid ? 1 : 0)] - h[i - (x > 0 ? 1 : 0)];
      final dy = h[i + (y < _grid ? _n : 0)] - h[i - (y > 0 ? _n : 0)];
      final altitude = (h[i] - low) / relief;
      final slope =
          (dx * .8 + dy * .6) / math.max(1.0, path.meters * 6 / _grid);
      final light = (.14 + altitude * .45 + slope * 1.35).clamp(0.0, 1.0);
      final tone = Color.lerp(
        const Color(0xff0a2432),
        const Color(0xff5ebba7),
        light,
      )!;
      colors[i] = Color.lerp(
        tone,
        const Color(0xffffdda1),
        (altitude * light * .93).clamp(0.0, 1.0),
      )!.toARGB32();
    }
  }
  final scale = math.min(.27 / relief, 2.7 / path.meters);
  for (var i = 0; i < h.length; i++) {
    h[i] = (h[i] - low) * scale;
  }
  return FilmTerrain(h, colors, indices);
}
