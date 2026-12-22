import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'rider_atlas.dart';

/// Native overview shared with the downloaded ride and the WebGL fallback.
class AtlasSketch extends StatelessWidget {
  final RiderAtlas atlas;
  final int? recording;
  final bool preview;
  final ValueChanged<int>? onSelect;
  const AtlasSketch({
    super.key,
    required this.atlas,
    this.recording,
    this.preview = false,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final day = Theme.of(context).brightness == Brightness.light;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (_, box) {
          final view = _Projection(
            atlas,
            recording,
            box.biggest,
            preview,
            onSelect != null,
          );
          return GestureDetector(
            onTapUp: onSelect == null
                ? null
                : (details) {
                    final id = view.nearest(details.localPosition);
                    if (id != null) onSelect!(id);
                  },
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(child: CustomPaint(painter: _Land(view, day))),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: reduced || view.metrics.isEmpty
                      ? Duration.zero
                      : const Duration(milliseconds: 940),
                  curve: Curves.easeOutCubic,
                  builder: (_, value, _) =>
                      CustomPaint(painter: _Ink(view, value, day)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Projection {
  final regions = <String, Path>{};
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

  final ends = <(Offset, Offset)>[];
  final passes = <(String, Offset)>[];
  final metrics = <ui.PathMetric>[];
  final bool preview;
  final double gutter;

  _Projection(
    RiderAtlas atlas,
    int? recording,
    Size size,
    this.preview,
    bool interactive,
  ) : gutter = preview
          ? (size.height > 250 ? 66 : 50)
          : interactive && size.height < 500
          ? 58
          : 0 {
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
    final k = math.cos((top + bottom) * math.pi / 360);
    final zoom = math.min(
      size.width * .78 / math.max(.0001, (right - left) * k),
      (size.height - gutter) *
          (preview ? .81 : .73) /
          math.max(.0001, top - bottom),
    );
    Offset project(RoadPoint p) => Offset(
      size.width / 2 + (p.$1 - (right + left) / 2) * zoom * k,
      (size.height + gutter) / 2 - (p.$2 - (bottom + top) / 2) * zoom,
    );
    final visible = Offset.zero & size;
    for (final region in atlas.regions.entries) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in region.value) {
        path.addPolygon(ring.map(project).toList(), true);
      }
      if (visible.overlaps(path.getBounds())) regions[region.key] = path;
    }
    for (final entry in atlas.visits.entries) {
      final p = entry.key.point;
      if (p == null || !entry.value.any(traces.containsKey)) continue;
      final center = project(p);
      if (visible.contains(center)) passes.add((entry.key.name, center));
    }
    var samples = 0;
    for (final e in traces.entries) {
      final lines = <List<Offset>>[];
      for (final line in e.value) {
        if (line.length < 2) continue;
        final points = line.map(project).toList();
        roads.addPolygon(points, false);
        lines.add(points);
        if (regions.isNotEmpty || passes.isNotEmpty) _markRoad(points);
        samples += points.length;
      }
      if (lines.isEmpty) continue;
      paths[e.key] = lines;
      ends.add((lines.first.first, lines.last.last));
    }
    // Avoid allocating an animated path per leg on very large logbooks.
    if (samples <= 18000 && paths.length <= 64) {
      metrics.addAll(roads.computeMetrics());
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

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.clipRect(rect);
    final ink = day ? const Color(0xff174549) : const Color(0xffc7ede9);
    final base = day ? const Color(0xffecf4e9) : const Color(0xff0a1c2a);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: day
              ? const [Color(0xffeff2dc), Color(0xffabd4cb)]
              : const [Color(0xff193f46), Color(0xff091a29)],
        ).createShader(rect),
    );
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final areas = Path();
    for (final e in view.regions.entries) {
      final colors = day
          ? const [0xff58a993, 0xff85bf88, 0xfffcf8df, 0xff63c2bf]
          : const [0xff007173, 0xff398770, 0xff254977, 0xff0f594e];
      canvas.drawPath(
        e.value,
        Paint()
          ..color = Color(colors[e.key.codeUnits.first % colors.length])
              .withValues(alpha: .28),
      );
      areas.addPath(e.value, Offset.zero);
    }
    for (final (width, alpha) in [
      (16.0, .04),
      (7.0, .08),
      (2.6, .65),
      (.9, .38),
    ]) {
      canvas.drawPath(
        areas,
        pen
          ..strokeWidth = width
          ..color = (width == 2.6 ? base : ink).withValues(alpha: alpha),
      );
    }
    // Labels stay on their actual polygons, clear of the tracks and the controls.
    final avoid = <Rect>[
      Rect.fromLTWH(0, 0, size.width, view.preview ? view.gutter + 4 : 64),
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
      final title = text(name, 11, ink);
      for (final dir in [1, -1]) {
        final x = dir > 0 ? p.dx + 18 : p.dx - title.width - 18;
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
            ..color = ink,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(label, const Radius.circular(7)),
          Paint()..color = base,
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
      if (area.width < 56 || area.height < 30) continue;
      final title = text(
        e.key.toUpperCase(),
        10,
        ink.withValues(alpha: .76),
        spacing: 1.2,
      );
      final center = area.center;
      for (final offset in [
        Offset.zero,
        Offset(area.width * .23, 0),
        Offset(-area.width * .23, 0),
        Offset(0, area.height * .27),
        Offset(0, -area.height * .27),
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
            view.crossesRoad(r)) {
          continue;
        }
        title.paint(canvas, r.topLeft);
        avoid.add(r.inflate(15));
        break;
      }
      title.dispose();
    }
    canvas.drawPath(
      view.roads,
      pen
        ..strokeWidth = 7
        ..color = ink.withValues(alpha: .2),
    );
  }

  @override
  bool shouldRepaint(_Land old) => view != old.view || day != old.day;
}

class _Ink extends CustomPainter {
  final _Projection view;
  final double t;
  final bool day;
  _Ink(this.view, this.t, this.day);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final path = t >= 1 || view.metrics.isEmpty ? view.roads : Path();
    if (path != view.roads) {
      for (final metric in view.metrics) {
        path.addPath(metric.extractPath(0, metric.length * t), Offset.zero);
      }
    }
    final trace = day ? const Color(0xff006857) : const Color(0xff60efce);
    final contrast = day ? const Color(0xfff6fff9) : const Color(0xff081928);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      path,
      pen
        ..color = contrast
        ..strokeWidth = 7.5,
    );
    canvas.drawPath(
      path,
      pen
        ..color = trace
        ..strokeWidth = 3.6,
    );
    final marker = Paint();
    const night = Color(0xff0b2530);
    for (final (start, end) in view.ends.take(40)) {
      canvas.drawCircle(start, 6, marker..color = night);
      canvas.drawCircle(start, 4.2, marker..color = const Color(0xfff7fffa));
      if (t > .75) {
        final scale = (t - .75) * 4;
        canvas.drawCircle(end, 5.3 * scale, marker..color = night);
        canvas.drawCircle(
          end,
          3.4 * scale,
          marker..color = const Color(0xffff995a),
        );
      }
    }
    for (final (_, p) in view.passes.take(20)) {
      if (view.ends.any(
        (e) => (e.$1 - p).distance < 12 || (e.$2 - p).distance < 12,
      )) {
        continue;
      }
      canvas.drawCircle(p, 7, marker..color = night);
      canvas.drawPath(
        Path()..addPolygon([
          p + const Offset(-4, 3),
          p + const Offset(0, -4),
          p + const Offset(4, 3),
        ], true),
        marker..color = const Color(0xffffc38e),
      );
    }
  }

  @override
  bool shouldRepaint(_Ink old) =>
      view != old.view || t != old.t || day != old.day;
}
