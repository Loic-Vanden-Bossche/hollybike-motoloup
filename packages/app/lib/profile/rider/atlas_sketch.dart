import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show mapEquals, setEquals;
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
    if (preview && onSelect == null) {
      return _AtlasCover(atlas: atlas, recording: recording, day: day);
    }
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
          final view = _Projection(
            widget.atlas,
            widget.recording,
            size,
            true,
            false,
          );
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder)..scale(scale);
          _Land(view, widget.day).paint(canvas, size);
          _Ink(view, 1, widget.day).paint(canvas, size);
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

  double routeWidth = 3.8;
  double get outlineWidth => preview ? routeWidth * 2 : 8;
  double get shadowWidth => preview ? routeWidth * 2.5 : 10;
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
    // Several kilometres can fit in one pixel on the national overview.
    // Thin the strokes as the visible area grows, keeping short rides legible.
    if (preview) routeWidth = (zoom * .04).clamp(1.7, 3.2);
    Offset project(RoadPoint p) => Offset(
      size.width / 2 + (p.$1 - (right + left) / 2) * zoom * k,
      (size.height + gutter) / 2 - (p.$2 - (bottom + top) / 2) * zoom,
    );
    final visible = Offset.zero & size;
    // Drop subpixel samples only in the non-zoomable thumbnail. The original
    // legs, pass detection and hit testing keep their GPS precision.
    List<Offset> projectLine(RoadLine line, double spacing) {
      if (!preview || line.length < 3) return line.map(project).toList();
      final threshold = spacing * spacing / (zoom * zoom);
      var previous = line.first;
      final points = [project(previous)];
      for (var i = 1; i < line.length - 1; i++) {
        final p = line[i];
        final dx = (p.$1 - previous.$1) * k, dy = p.$2 - previous.$2;
        if (dx * dx + dy * dy < threshold) continue;
        points.add(project(p));
        previous = p;
      }
      points.add(project(line.last));
      return points;
    }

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
      for (final ring in region.value) {
        final points = projectLine(ring, 1.15);
        if (points.length >= 3) path.addPolygon(points, true);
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
      if (preview &&
          (passes.length >= 20 ||
              passes.any((p) => (p.$2 - center).distanceSquared < 14 * 14))) {
        continue;
      }
      passes.add((entry.key.name, center));
    }
    var samples = 0;
    for (final e in traces.entries) {
      final lines = <List<Offset>>[];
      for (final line in e.value) {
        if (line.length < 2) continue;
        final points = projectLine(line, .45);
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
    if (!preview && samples <= 18000 && paths.length <= 64) {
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

  void _paintRegions(Canvas canvas, Rect rect, Color ink) {
    LinearGradient slope(Color light, Color dark) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [light, dark],
    );

    final terrain = day
        ? slope(const Color(0xffe8eee6), const Color(0xffc7dfcc))
        : slope(const Color(0xff132333), const Color(0xff19464b));
    final land = Paint();
    if (!view.preview || view.regions.isEmpty) {
      land.shader = terrain.createShader(rect);
    }
    if (view.regions.isEmpty) {
      // Standalone offline tracks may have no regional basemap at all.
      canvas.drawRect(rect, land);
      return;
    }
    final sea = Paint()
      ..color = day ? const Color(0xff62bcca) : const Color(0xff0c3449);
    if (view.preview) {
      sea.shader =
          (day
                  ? slope(const Color(0xffd0eae0), const Color(0xff8bcbd0))
                  : slope(const Color(0xff112e42), const Color(0xff0a2439)))
              .createShader(rect);
    }
    canvas.drawRect(rect, sea);
    final highlight = Paint()
      ..shader =
          (day
                  ? slope(const Color(0xffc7e4c4), const Color(0xff76bfae))
                  : slope(const Color(0xff234957), const Color(0xff12605a)))
              .createShader(rect);
    final relief = day
        ? slope(const Color(0xffe3f0d9), const Color(0xffb5dccd))
        : slope(const Color(0xff183043), const Color(0xff173e45));
    final borders = Path();
    for (final e in view.regions.entries) {
      final visited = view.visited.contains(e.key);
      if (view.preview) {
        if (!visited) land.shader = relief.createShader(e.value.getBounds());
        borders.addPath(e.value, Offset.zero);
      }
      canvas.drawPath(e.value, visited ? highlight : land);
    }

    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    if (!view.preview) {
      pen
        ..strokeWidth = .7
        ..color = ink.withValues(alpha: .25);
      for (final area in view.regions.values) {
        canvas.drawPath(area, pen);
      }
      return;
    }
    // A single centred shadow and hairline for the entire cached thumbnail.
    canvas.drawPath(
      borders,
      pen
        ..strokeWidth = 0
        ..color = day ? const Color(0xc6284f4b) : const Color(0xcf030e1e)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.15),
    );
    canvas.drawPath(
      borders,
      pen
        ..maskFilter = null
        ..color = day ? const Color(0xb0fcfff4) : const Color(0x75b0dbd9),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.clipRect(rect);
    final ink = day ? const Color(0xff193e47) : const Color(0xffe1efeb);
    _paintRegions(canvas, rect, ink);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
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
    final passInk = day ? const Color(0xff883a12) : const Color(0xffffcc98);
    final passBackground = switch ((view.preview, day)) {
      (true, true) => const Color(0xf0f6fcf5),
      (true, false) => const Color(0xf00c2531),
      (false, true) => const Color(0xfffffdf1),
      (false, false) => const Color(0xff10232f),
    };
    int count = 0;
    for (final (name, p) in view.passes) {
      if (count >= (view.preview ? 1 : 4)) break;
      final title = text(
        name,
        view.preview ? 11 : 11.5,
        view.preview ? ink : passInk,
      );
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
            ..color = ink,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(label, const Radius.circular(7)),
          Paint()..color = passBackground,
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
        ..strokeCap = StrokeCap.round
        ..strokeWidth = view.shadowWidth
        ..color = (day ? const Color(0xff094545) : const Color(0xff010915))
            .withValues(alpha: .16),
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
    final trace = day ? const Color(0xff007a69) : const Color(0xff56f4ce);
    final contrast = day ? const Color(0xfffafffb) : const Color(0xff031826);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      path,
      pen
        ..color = contrast
        ..strokeWidth = view.outlineWidth,
    );
    canvas.drawPath(
      path,
      pen
        ..color = trace
        ..strokeWidth = view.routeWidth,
    );
    final marker = Paint();
    const outline = Color(0xff0a1e2b);
    void dot(Offset p, Color fill, double radius, [double scale = 1]) {
      canvas.drawCircle(p, (radius + 1.8) * scale, marker..color = outline);
      canvas.drawCircle(p, radius * scale, marker..color = fill);
    }

    const departure = Color(0xffeffff9);
    const finish = Color(0xffffa766);
    final rides = view.ends.take(40);
    if (view.preview) {
      // Match MapLibre's two-tone marker for nearby starts and finishes.
      // Keep the marker anchored to a real stop.
      final pins = [for (final (_, p) in view.passes) p];
      bool free(Offset p) =>
          !pins.any((a) => (a - p).distanceSquared < 14 * 14);
      for (final (start, _) in rides) {
        if (!free(start)) continue;
        pins.add(start);
        dot(start, departure, 4.5);
        if (rides.any((r) => (r.$2 - start).distanceSquared < 14 * 14)) {
          canvas.drawCircle(start, 2.8, marker..color = finish);
        }
      }
      for (final (_, end) in rides) {
        if (!free(end)) continue;
        pins.add(end);
        dot(end, finish, 3.4);
      }
    } else {
      for (final (start, end) in rides) {
        dot(start, departure, 6);
        if (t > .75) dot(end, finish, 4, (t - .75) * 4);
      }
    }
    for (final (_, p) in view.passes.take(20)) {
      dot(p, const Color(0xffffb776), 4.5);
    }
  }

  @override
  bool shouldRepaint(_Ink old) =>
      view != old.view || t != old.t || day != old.day;
}
