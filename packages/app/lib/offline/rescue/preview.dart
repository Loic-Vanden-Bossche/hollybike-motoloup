import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../journey/navigation/guide_route.dart';

/// Local vector preview. Every polyline is independent, including GPX gaps.
class RescuePreview extends StatelessWidget {
  final List<List<Location>> lines;
  final List<Location> bypass, closed;
  final Location? selected;
  final double height;
  const RescuePreview({
    super.key,
    required this.lines,
    this.bypass = const [],
    this.closed = const [],
    this.selected,
    this.height = 155,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: c.surface,
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: CustomPaint(painter: _Map(lines, bypass, closed, selected, c)),
        ),
      ),
    );
  }
}

class _Map extends CustomPainter {
  final List<List<Location>> lines;
  final List<Location> bypass, closed;
  final Location? selected;
  final ColorScheme c;
  const _Map(this.lines, this.bypass, this.closed, this.selected, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    final all = selected != null
        ? [selected!]
        : (bypass.isNotEmpty || closed.isNotEmpty)
        ? [...bypass, ...closed]
        : lines.expand((e) => e).toList();
    if (all.isEmpty) return;
    final ref = all.first;
    var left = 0.0, top = 0.0, right = 0.0, bottom = 0.0;
    Offset project(Location p) =>
        Offset((p.x - ref.x) * ref.eastScale, (ref.y - p.y) * 111195);
    for (final p in all) {
      final v = project(p);
      left = math.min(left, v.dx);
      right = math.max(right, v.dx);
      top = math.min(top, v.dy);
      bottom = math.max(bottom, v.dy);
    }
    final span = selected == null ? 100.0 : 800.0;
    final scale = math.min(
      (size.width - 36) / math.max(span, right - left),
      (size.height - 36) / math.max(span, bottom - top),
    );
    final offset =
        Offset(size.width / 2, size.height / 2) -
        Offset((left + right) / 2, (top + bottom) / 2) * scale;
    Offset to(Location p) => offset + project(p) * scale;
    final grid = Paint()
      ..color = c.outline.withValues(alpha: .12)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 32) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    void line(
      List<Location> points,
      Color color,
      double width, {
      bool dotted = false,
    }) {
      if (points.length < 2) return;
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final first = to(points.first);
      final path = Path()..moveTo(first.dx, first.dy);
      for (final p in points.skip(1)) {
        final next = to(p);
        path.lineTo(next.dx, next.dy);
      }
      if (dotted) {
        for (final metric in path.computeMetrics()) {
          for (double at = 0; at < metric.length; at += 12) {
            canvas.drawPath(
              metric.extractPath(at, math.min(metric.length, at + 5)),
              paint,
            );
          }
        }
      } else {
        canvas.drawPath(path, paint);
      }
    }

    for (final path in lines) {
      line(path, c.secondary, 3);
      if (path.isNotEmpty) {
        canvas.drawCircle(to(path.first), 4, Paint()..color = c.secondary);
        canvas.drawCircle(to(path.last), 5, Paint()..color = c.onPrimary);
      }
    }
    line(closed, c.error, 6);
    line(bypass, c.onPrimary, 4, dotted: true);
    if (selected != null) {
      canvas.drawCircle(to(selected!), 11, Paint()..color = c.surface);
      canvas.drawCircle(to(selected!), 7, Paint()..color = c.error);
    }
  }

  @override
  bool shouldRepaint(_Map old) =>
      old.lines != lines ||
      old.bypass != bypass ||
      old.closed != closed ||
      old.selected != selected ||
      old.c != c;
}
