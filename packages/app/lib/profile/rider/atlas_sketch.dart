import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import 'package:material_ui/material_ui.dart';

import 'atlas_paper.dart';
import 'rider_atlas.dart';

/// Native overview shared with the downloaded ride and the WebGL fallback.
class AtlasSketch extends StatefulWidget {
  final RiderAtlas atlas;
  final int? recording;
  final bool preview;
  final bool paintSheet;
  final ValueChanged<int>? onSelect;
  const AtlasSketch({
    super.key,
    required this.atlas,
    this.recording,
    this.preview = false,
    this.paintSheet = true,
    this.onSelect,
  });

  @override
  State<AtlasSketch> createState() => _AtlasSketchState();
}

class _AtlasSketchState extends State<AtlasSketch> {
  (RiderAtlas, int?, Size, bool)? _camera;
  late _Projection _view;

  @override
  Widget build(BuildContext context) {
    final day = Theme.of(context).brightness == Brightness.light;
    if (widget.preview && widget.paintSheet && widget.onSelect == null) {
      return _AtlasCover(
        atlas: widget.atlas,
        recording: widget.recording,
        day: day,
      );
    }
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (_, box) {
          final camera = (
            widget.atlas,
            widget.recording,
            box.biggest,
            widget.preview,
          );
          if (camera != _camera) {
            _camera = camera;
            _view = _Projection(camera.$1, camera.$2, camera.$3, camera.$4);
          }
          final view = _view;
          return GestureDetector(
            onTapUp: widget.onSelect == null
                ? null
                : (details) {
                    final id = view.nearest(details.localPosition);
                    if (id != null) widget.onSelect?.call(id);
                  },
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(isComplex: true, painter: _Land(view, day)),
                CustomPaint(painter: _Ink(view, day)),
                if (widget.paintSheet) CustomPaint(painter: AtlasSheet(day)),
              ],
            ),
          );
        },
      ),
    );
  }
}

// A repaint boundary alone still lets the raster thread replay thousands
// of path commands each time the card moves. Keep one bounded image for the
// lifetime of the journal, including scrolls outside the sliver cache.
class _AtlasCover extends StatefulWidget {
  final RiderAtlas atlas;
  final int? recording;
  final bool day;

  const _AtlasCover({
    required this.atlas,
    required this.recording,
    required this.day,
  });

  @override
  State<_AtlasCover> createState() => _AtlasCoverState();
}

class _AtlasCoverState extends State<_AtlasCover>
    with AutomaticKeepAliveClientMixin {
  (int?, bool, Size, double)? _key;
  ui.Image? _image;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(_AtlasCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.atlas, current = widget.atlas;
    if (identical(old, current)) return;
    // Applying the same journal filter recreates the maps but shares all
    // underlying GPS lines and borders. Never walk the samples to compare.
    if (!identical(old.regions, current.regions) ||
        !identical(old.regionBounds, current.regionBounds) ||
        !identical(old.departmentTones, current.departmentTones) ||
        !mapEquals(old.traces, current.traces) ||
        old.visits.length != current.visits.length ||
        old.visits.entries.any(
          (e) => !setEquals(e.value, current.visits[e.key]),
        )) {
      _key = null;
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final density = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        final scale = math.min(math.min(density, 2.0), 1200 / size.longestSide);
        final key = (widget.recording, widget.day, size, scale);
        if (key != _key) {
          final view = _Projection(widget.atlas, widget.recording, size, true);
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder)..scale(scale);
          _Land(view, widget.day).paint(canvas, size);
          _Ink(view, widget.day).paint(canvas, size);
          AtlasSheet(widget.day).paint(canvas, size);
          final picture = recorder.endRecording();
          final image = picture.toImageSync(
            (size.width * scale).ceil(),
            (size.height * scale).ceil(),
          );
          picture.dispose();
          _image?.dispose();
          _image = image;
          _key = key;
        }
        return RawImage(
          image: _image,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.low,
        );
      },
    );
  }
}

class _Projection {
  final regions = <String, Path>{};
  final visited = <String>{};
  final roads = Path();
  final paths = <int, List<List<Offset>>>{};
  // Place labels using a small occupancy grid. Scanning every GPS sample
  // for every candidate label is prohibitively slow for a full logbook.
  final _occupied = <(int, int)>{};

  void _markRoad(List<Offset> line) {
    var a = line.first;
    for (final b in line) {
      final dx = b.dx - a.dx, dy = b.dy - a.dy;
      final n = math.max(1, (math.max(dx.abs(), dy.abs()) / 6).ceil());
      for (int i = 0; i <= n; i++) {
        _occupied.add(((a.dx + dx * i / n) ~/ 12, (a.dy + dy * i / n) ~/ 12));
      }
      a = b;
    }
  }

  bool crossesRoad(Rect label) {
    final r = label.inflate(6);
    for (int x = r.left ~/ 12; x <= r.right ~/ 12; x++) {
      for (int y = r.top ~/ 12; y <= r.bottom ~/ 12; y++) {
        if (_occupied.contains((x, y))) return true;
      }
    }
    return false;
  }

  final Map<String, int> tones;
  final stitches = Path();
  double routeWidth = 3.8;
  double get outlineWidth => routeWidth + (preview ? 2 : 2.8);
  final ends = <(Offset, Offset)>[];
  final passes = <(String, Offset)>[];
  final bool preview;
  final double gutter;

  _Projection(RiderAtlas atlas, int? recording, Size size, this.preview)
    : gutter = preview ? (size.height > 250 ? 66 : 50) : 0,
      tones = atlas.departmentTones {
    final traces = recording == null
        ? atlas.traces
        : {recording: atlas.traces[recording]!};
    if (traces.isEmpty) return;
    var left = 180.0, right = -180.0, bottom = 90.0, top = -90.0;
    for (final line in traces.values.expand((e) => e)) {
      for (final (x, y) in line) {
        left = math.min(left, x);
        right = math.max(right, x);
        bottom = math.min(bottom, y);
        top = math.max(top, y);
      }
    }
    // Match MapLibre's Web Mercator camera so the ink stays put when
    // detailed street tiles arrive, including on tall north-south trips.
    final high = mercatorNorth(top), low = mercatorNorth(bottom);
    const maxScale = 512 * (1 << 15) / 360;
    final scale = math.min(
      maxScale,
      math.min(
        size.width * .78 / math.max(.0001, right - left),
        (size.height - gutter) *
            (preview ? .81 : .73) /
            math.max(.0001, high - low),
      ),
    );
    final zoom = math.log(scale * 360 / 512) / math.ln2;
    routeWidth = preview
        ? (zoom - 2).clamp(2, 3.8)
        : 3 + (zoom - 6).clamp(0, 4) * .5;
    Offset project(RoadPoint p) => Offset(
      size.width / 2 + (p.$1 - (right + left) / 2) * scale,
      (size.height + gutter) / 2 -
          (mercatorNorth(p.$2) - (low + high) / 2) * scale,
    );
    final visible = Offset.zero & size;
    // Keep all GPS samples for hit testing, thinning only the cached cover.
    List<Offset> projectLine(RoadLine line, double spacing) {
      if (!preview || line.length < 3) return line.map(project).toList();
      final points = [project(line.first)];
      for (var i = 1; i < line.length - 1; i++) {
        final point = project(line[i]);
        if ((point - points.last).distanceSquared >= spacing * spacing) {
          points.add(point);
        }
      }
      points.add(project(line.last));
      return points;
    }

    final centerX = size.width / 2 - (right + left) * scale / 2;
    final centerY = (size.height + gutter) / 2 + (low + high) * scale / 2;
    final useOverview = scale <= 90;
    for (final region in atlas.regions.entries) {
      // Selecting one local ride can leave a national atlas behind it.
      final box = atlas.regionBounds[region.key];
      if (box != null &&
          !visible.overlaps(
            Rect.fromPoints(
              project((box.left, box.top)),
              project((box.right, box.bottom)),
            ),
          )) {
        continue;
      }
      final path = Path()..fillType = PathFillType.evenOdd;
      final rings = useOverview ? atlas.overview[region.key] : null;
      if (rings != null) {
        for (final ring in rings) {
          final points = <Offset>[];
          final minimum = (preview ? 1.15 : .40) / scale;
          double x = double.infinity, y = double.infinity;
          for (final p in ring) {
            final dx = p.dx - x, dy = p.dy - y;
            if (dx * dx + dy * dy < minimum * minimum) continue;
            x = p.dx;
            y = p.dy;
            points.add(Offset(centerX + x * scale, centerY - y * scale));
          }
          if (points.length >= 3) path.addPolygon(points, true);
        }
      } else {
        for (final ring in region.value) {
          path.addPolygon(projectLine(ring, 1.15), true);
        }
      }
      if (visible.overlaps(path.getBounds())) regions[region.key] = path;
    }
    for (final entry in atlas.visits.entries) {
      if (!entry.value.any(traces.containsKey)) continue;
      final p = entry.key.point;
      if (p == null) {
        visited.add(entry.key.name);
        continue;
      }
      final center = project(p);
      if (!visible.contains(center)) continue;
      if (passes.length >= 20 ||
          passes.any((p) => (p.$2 - center).distanceSquared < 15 * 15)) {
        continue;
      }
      passes.add((entry.key.name, center));
    }
    var stitchBudget = 2200;
    for (final e in traces.entries) {
      final lines = <List<Offset>>[];
      for (final line in e.value) {
        if (line.length < 2) continue;
        final points = projectLine(line, .45);
        roads.addPolygon(points, false);
        lines.add(points);
        if (regions.isNotEmpty || passes.isNotEmpty) _markRoad(points);
        // A broken centre line recalls a pen on a paper touring map.
        // Never join two legs across a gap in the recording.
        if (routeWidth >= 3.6 && stitchBudget > 0) {
          var next = 3.0;
          for (var i = 1; i < points.length && stitchBudget > 0; i++) {
            final a = points[i - 1], delta = points[i] - a;
            final length = delta.distance;
            while (next < length && stitchBudget > 0) {
              final middle = a + delta * (next / length);
              final half = delta * (1.7 / length);
              stitches.moveTo(middle.dx - half.dx, middle.dy - half.dy);
              stitches.lineTo(middle.dx + half.dx, middle.dy + half.dy);
              next += 10;
              stitchBudget--;
            }
            next -= length;
          }
        }
      }
      if (lines.isEmpty) continue;
      paths[e.key] = lines;
      ends.add((lines.first.first, lines.last.last));
    }
  }

  int? nearest(Offset tap) {
    int? id;
    double best = 18 * 18;
    for (final e in paths.entries) {
      for (final line in e.value) {
        for (var i = 1; i < line.length; i++) {
          final start = line[i - 1];
          final delta = line[i] - start, offset = tap - start;
          final t = delta.distanceSquared == 0
              ? 0.0
              : ((offset.dx * delta.dx + offset.dy * delta.dy) /
                        delta.distanceSquared)
                    .clamp(0.0, 1.0);
          final d = (offset - delta * t).distanceSquared;
          if (d < best) {
            best = d;
            id = e.key;
          }
        }
      }
    }
    return id;
  }
}

class _Land extends CustomPainter {
  final _Projection view;
  final bool day;
  _Land(this.view, this.day);

  void _paintRegions(Canvas canvas, Rect rect, AtlasPaper colors) {
    final fill = Paint();
    canvas.drawRect(
      rect,
      fill..color = view.regions.isEmpty ? colors.land : colors.water,
    );
    final borders = Path(), explored = Path();
    for (final e in view.regions.entries) {
      final visited = view.visited.contains(e.key);
      final tone = view.tones[e.key];
      final color = tone == null
          ? (visited ? colors.tints.first : colors.land)
          : (visited ? colors.visited : colors.tints)[tone];
      final path = e.value;
      fill.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(color, colors.light, .18)!,
          color,
          Color.lerp(color, colors.shade, .10)!,
        ],
      ).createShader(path.getBounds());
      canvas.drawPath(path, fill);
      borders.addPath(path, Offset.zero);
      if (visited) explored.addPath(path, Offset.zero);
    }
    // Offset keylines imply shallow relief without blurring every polygon.
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.translate(.55, 1);
    canvas.drawPath(
      borders,
      pen
        ..strokeWidth = 1.65
        ..color = colors.shade.withValues(alpha: .23),
    );
    canvas.restore();
    canvas.drawPath(
      borders,
      pen
        ..strokeWidth = 1.8
        ..color = colors.light.withValues(alpha: .85),
    );
    canvas.drawPath(
      borders,
      pen
        ..strokeWidth = .65
        ..color = colors.edge.withValues(alpha: .89),
    );
    canvas.drawPath(
      explored,
      pen
        ..strokeWidth = 1.15
        ..color = colors.trail.withValues(alpha: .78),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.clipRect(rect);
    final colors = AtlasPaper(day);
    final ink = colors.ink;
    _paintRegions(canvas, rect, colors);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    // Labels stay on their actual polygons, clear of the tracks and the controls.
    final avoid = <Rect>[
      Rect.fromLTWH(0, 0, size.width, view.preview ? view.gutter + 4 : 12),
    ];
    bool free(Rect r) =>
        rect.deflate(8).contains(r.topLeft) &&
        rect.deflate(8).contains(r.bottomRight) &&
        !avoid.any(r.overlaps);
    TextPainter text(
      String value,
      double fontSize,
      Color color, {
      double spacing = 0,
    }) => TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w700,
          fontSize: fontSize,
          letterSpacing: spacing,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    int count = 0;
    for (final (name, p) in view.passes) {
      if (count >= (view.preview ? 1 : 4)) break;
      final title = text(name, view.preview ? 11 : 11.5, colors.copper);
      final towardsCenter = p.dx > size.width / 2 ? -1 : 1;
      for (final distance in [18, -18, 30, -30]) {
        final dx = distance * towardsCenter;
        final x = p.dx + dx - (dx < 0 ? title.width : 0);
        final label = Rect.fromLTWH(
          x,
          p.dy - title.height / 2,
          title.width,
          title.height,
        ).inflate(6);
        if (!free(label) || view.crossesRoad(label.deflate(5))) continue;
        canvas.drawLine(
          p,
          label.center,
          pen
            ..strokeWidth = 1.2
            ..color = colors.copper,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(label, const Radius.circular(4)),
          Paint()..color = colors.paper,
        );
        title.paint(canvas, label.topLeft + const Offset(6, 6));
        avoid.add(label.inflate(8));
        count++;
        break;
      }
      title.dispose();
    }
    for (final e in view.regions.entries) {
      final area = e.value.getBounds().intersect(rect);
      if (area.width < 42 || area.height < 26) continue;
      final title = text(
        e.key.toUpperCase(),
        10,
        ink.withValues(alpha: .8),
        spacing: 1.2,
      );
      final center = area.center;
      for (final offset in [
        Offset.zero,
        Offset(area.width * .23, 0),
        Offset(-area.width * .23, 0),
        Offset(0, area.height * .27),
        Offset(0, -area.height * .27),
        if (area.height > 100)
          for (final dx in [-.27, .27])
            for (final dy in [-.35, .35])
              Offset(area.width * dx, area.height * dy),
      ]) {
        final r = Rect.fromCenter(
          center: center + offset,
          width: title.width,
          height: title.height,
        );
        if (!free(r) ||
            !e.value.contains(r.center) ||
            !e.value.contains(r.centerLeft) ||
            !e.value.contains(r.centerRight) ||
            !e.value.contains(r.topCenter) ||
            !e.value.contains(r.bottomCenter) ||
            view.crossesRoad(r)) {
          continue;
        }
        title.paint(canvas, r.topLeft);
        avoid.add(r.inflate(15));
        break;
      }
      title.dispose();
    }
  }

  @override
  bool shouldRepaint(_Land old) => view != old.view || day != old.day;
}

class _Ink extends CustomPainter {
  final _Projection view;
  final bool day;
  _Ink(this.view, this.day);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final colors = AtlasPaper(day);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.translate(.45, 1);
    canvas.drawPath(
      view.roads,
      pen
        ..color = colors.shade.withValues(alpha: .32)
        ..strokeWidth = view.outlineWidth + 1,
    );
    canvas.restore();
    canvas.drawPath(
      view.roads,
      pen
        ..color = colors.paper
        ..strokeWidth = view.outlineWidth,
    );
    canvas.drawPath(
      view.roads,
      pen
        ..color = colors.trail
        ..strokeWidth = view.routeWidth,
    );
    canvas.drawPath(
      view.stitches,
      pen
        ..color = colors.paper
        ..strokeWidth = 1.1,
    );

    final marker = Paint();
    void dot(Offset p, Color fill, double radius) {
      canvas.drawCircle(p, radius + 2.35, marker..color = colors.paper);
      canvas.drawCircle(p, radius + 1.35, marker..color = colors.ink);
      canvas.drawCircle(p, radius, marker..color = fill);
    }

    // Use the same two-tone pin on the cover, during loading and offline.
    // Nearby loops and passes should never turn into a wall of pins.
    final rides = view.ends.take(40);
    final pins = [for (final (_, p) in view.passes) p];
    bool free(Offset p) => !pins.any((a) => (a - p).distanceSquared < 15 * 15);
    for (final (start, _) in rides) {
      if (!free(start)) continue;
      pins.add(start);
      dot(start, colors.paper, view.preview ? 4.1 : 5);
      if (rides.any((r) => (r.$2 - start).distanceSquared < 15 * 15)) {
        canvas.drawCircle(
          start,
          view.preview ? 2.65 : 3.3,
          marker..color = colors.pin,
        );
      }
    }
    for (final (_, end) in rides) {
      if (!free(end)) continue;
      pins.add(end);
      dot(end, colors.pin, view.preview ? 3.1 : 4);
    }
    for (final (_, p) in view.passes) {
      dot(p, colors.pin, view.preview ? 3.4 : 4);
    }
  }

  @override
  bool shouldRepaint(_Ink old) => view != old.view || day != old.day;
}
