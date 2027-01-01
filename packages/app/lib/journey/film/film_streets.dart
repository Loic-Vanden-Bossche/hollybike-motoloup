import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'film_map.dart';

const _page = Rect.fromLTWH(0, 0, 360, 640);
const _focus = Offset(180, 360);
const _focal = 1000.0;
const _scale = 360 / 240;
const _distance = _focal / _scale;
final _sin = math.sin(58 * math.pi / 180);
final _cos = math.cos(58 * math.pi / 180);
final _districts = Expando<_Streets>();

// A plane at z = 0 goes through the same perspective divide as the buildings.
// Paint street casings and round joins in metres, not constant screen pixels.
final _ground = Float64List.fromList([
  _scale,
  0,
  0,
  0,
  0,
  _scale * _cos,
  0,
  -_sin / _distance,
  0,
  0,
  1,
  0,
  0,
  0,
  0,
  1,
]);

/// Daytime street view. All input positions, including those subsequently
/// projected by the caller, are in the same local Mercator frame.
Offset Function(Offset) drawFilmStreets(
  Canvas c,
  FilmDistrict district,
  Offset center,
  double meters,
  double angle, {
  ColorFilter? filter,
}) {
  final cached = _districts[district];
  final scene = cached != null && cached.meters == meters
      ? cached
      : (_districts[district] = _Streets(district, meters));
  final origin = (center - district.center) * meters;
  final a = math.cos(angle), b = math.sin(angle);
  Offset rotate(Offset v) => Offset(a * v.dx - b * v.dy, b * v.dx + a * v.dy);
  Offset project(Offset p) => _project(rotate((p - center) * meters), 0);

  c.save();
  c.clipRect(_page);
  // Keep the reusable geometry independent of club colors, and avoid a
  // full-frame offscreen layer for each street view in the movie.
  final fill = Paint()..colorFilter = filter;
  c.drawRect(_page, fill..color = const Color(0xfff5f1e7));
  c.save();
  c.translate(_focus.dx, _focus.dy);
  c.transform(_ground);
  c.rotate(angle);
  c.translate(-origin.dx, -origin.dy);
  scene.ground(c, filter);
  c.restore();

  // Test bounding circles against the inclined frustum before projecting
  // individual vertices. A roof can remain in frame below the near edge.
  final visible = <({double depth, _Block block})>[];
  for (final block in scene.blocks) {
    final p = rotate(block.center - origin);
    final r = block.radius;
    final farDepth = _distance - _sin * (p.dy - r);
    if (p.dx.abs() - r > 181 * farDepth / _focal ||
        _focal * (_cos * (p.dy - r) - _sin * block.height) > 281 * farDepth ||
        p.dy + r < -1000) {
      continue;
    }
    visible.add((depth: p.dy, block: block));
  }
  visible.sort((a, b) {
    final order = a.depth.compareTo(b.depth);
    return order != 0 ? order : a.block.index.compareTo(b.block.index);
  });
  final rim = Paint()
    ..colorFilter = filter
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = .55
    ..color = const Color(0x9ffffbf0);
  for (final item in visible) {
    item.block.draw(c, origin, rotate, fill, rim);
  }
  // The distant end of the downloaded neighbourhood fades into the same
  // light mist as the Rues sky. Leave the nearby map and route unobscured.
  c.drawRect(
    _page,
    Paint()
      ..colorFilter = filter
      ..shader = Gradient.linear(
        Offset.zero,
        const Offset(0, 355),
        const [
          Color(0xffb5d8e5),
          Color(0xffe2eee9),
          Color(0x8be2eee9),
          Color(0x22e2eee9),
          Color(0x00e2eee9),
        ],
        const [0, .28, .42, .69, 1],
      ),
  );
  c.restore();
  return project;
}

Offset _project(Offset p, double height) {
  // Never reflect geometry behind the eye across the vanishing point.
  final depth = math.max(32.0, _distance - _sin * p.dy - _cos * height);
  final scale = _focal / depth;
  return Offset(
    _focus.dx + p.dx * scale,
    _focus.dy + (_cos * p.dy - _sin * height) * scale,
  );
}

// Camera-independent, reusable geometry. The weak key lets Flutter release
// the paths with the film and avoids storing native handles in FilmDistrict.
class _Streets {
  final double meters;
  final minor = Path(), major = Path(), shadow = Path();
  final blocks = <_Block>[];

  _Streets(FilmDistrict district, this.meters) {
    Offset local(Offset p) => (p - district.center) * meters;
    for (final road in district.roads) {
      if (road.points.length < 2) continue;
      (road.major ? major : minor).addPolygon(
        road.points.map(local).toList(),
        false,
      );
    }
    for (final building in district.buildings) {
      if (building.ring.length < 3 || building.height <= building.base) {
        continue;
      }
      final ring = building.ring.map(local).toList();
      var area = 0.0;
      var previous = ring.last;
      for (final p in ring) {
        area += previous.dx * p.dy - previous.dy * p.dx;
        previous = p;
      }
      if (area.abs() < .01) continue;
      blocks.add(
        _Block(
          blocks.length,
          area > 0 ? ring : ring.reversed.toList(),
          building.height,
          building.base,
          shadow,
        ),
      );
    }
  }

  void ground(Canvas c, ColorFilter? filter) {
    final stroke = Paint()
      ..colorFilter = filter
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    void road(Path path, double width, int color) {
      stroke.strokeWidth = width;
      stroke.color = Color(color);
      c.drawPath(path, stroke);
    }

    road(minor, 6, 0xffb8c5bd);
    road(minor, 4.7, 0xffffffff);
    road(major, 9.5, 0xffc39965);
    road(major, 8, 0xffffe5ae);
    c.drawPath(
      shadow,
      Paint()
        ..colorFilter = filter
        ..color = const Color(0x42355961),
    );
  }
}

class _Block {
  final int index;
  final List<Offset> ring;
  final double height, base;
  late final Offset center;
  late final double radius;
  late final Color roof;
  final walls = <({Color upper, Color lower})>[];

  _Block(this.index, this.ring, this.height, this.base, Path shadow) {
    // The light is fixed to the map, never to the changing camera bearing.
    // Its opposite azimuth projects the swept volume onto the road plane.
    const ray = Offset(.76604444, .64278761);
    final bottom = ray * (base * 1.28), top = ray * (height * 1.28);
    shadow.addPolygon([for (final p in ring) p + top], true);
    final tone = height <= 12
        ? Color.lerp(
            const Color(0xffe5ddd0),
            const Color(0xffc1d5df),
            height / 12,
          )!
        : Color.lerp(
            const Color(0xffc1d5df),
            const Color(0xff95b3bf),
            ((height - 12) / 33).clamp(0, 1),
          )!;
    roof = Color.lerp(tone, const Color(0xfffff9da), .15)!;
    var bounds = Rect.fromPoints(ring.first, ring.first);
    var a = ring.last;
    for (final b in ring) {
      bounds = bounds.expandToInclude(Rect.fromPoints(a, b));
      final edge = b - a;
      final sun =
          (edge.dx * ray.dy - edge.dy * ray.dx) / math.max(.001, edge.distance);
      if (sun > 0) {
        shadow.addPolygon([a + bottom, b + bottom, b + top, a + top], true);
      }
      final light = .40 + .20 * sun + .29 * math.max(0.0, sun);
      final upper = Color.lerp(const Color(0xff536c7a), tone, light)!;
      walls.add((
        upper: upper,
        lower: Color.lerp(upper, const Color(0xff355961), .29)!,
      ));
      a = b;
    }
    center = bounds.center;
    radius = (bounds.bottomRight - center).distance;
  }

  void draw(
    Canvas c,
    Offset origin,
    Offset Function(Offset) rotate,
    Paint fill,
    Paint rim,
  ) {
    final roofline = Path();
    final faces = <Offset>[];
    final shades = <Color>[];
    final start = rotate(ring.last - origin);
    var a = _project(start, height), foot = _project(start, base);
    roofline.moveTo(a.dx, a.dy);
    for (var i = 0; i < ring.length; i++) {
      final p = rotate(ring[i] - origin);
      final b = _project(p, height), ground = _project(p, base);
      roofline.lineTo(b.dx, b.dy);
      // Positive winding in screen coordinates. Skip the hidden faces and
      // shade all remaining facades in one draw per building.
      if ((b.dx - a.dx) * (foot.dy - a.dy) < (b.dy - a.dy) * (foot.dx - a.dx)) {
        final wall = walls[i];
        faces.addAll([a, b, foot, foot, b, ground]);
        shades.addAll([
          wall.upper,
          wall.upper,
          wall.lower,
          wall.lower,
          wall.upper,
          wall.lower,
        ]);
      }
      a = b;
      foot = ground;
    }
    if (faces.isNotEmpty) {
      final mesh = Vertices(VertexMode.triangles, faces, colors: shades);
      c.drawVertices(mesh, BlendMode.dst, fill);
      mesh.dispose();
    }
    roofline.close();
    c.drawPath(roofline, fill..color = roof);
    c.drawPath(roofline, rim);
  }
}
