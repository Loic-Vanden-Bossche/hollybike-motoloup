import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'guide_route.dart';
import 'guide_session.dart';

/// The forward view uses the route itself. It doesn't need tiles, a WebView
/// or a data connection. The arrow remains at the measured GPS position.
class GuideCanvas extends StatelessWidget {
  final GuideSession session;
  final bool day, valid;
  const GuideCanvas({
    super.key,
    required this.session,
    required this.day,
    required this.valid,
  });

  @override
  Widget build(BuildContext context) {
    final fix = session.fix;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final pose = _Pose(
      fix?.point ?? session.original.path.first,
      fix == null
          ? session.original.path.first.heading(session.original.point(25))
          : session.heading,
      session.off
          ? (session.gap + 120).clamp(240, 1100).toDouble()
          : session.until.clamp(160, 450).toDouble(),
    );
    return RepaintBoundary(
      child: TweenAnimationBuilder<_Pose>(
        tween: _Camera(end: pose),
        duration: reduced || !valid
            ? Duration.zero
            : const Duration(milliseconds: 620),
        curve: Curves.easeOutCubic,
        builder: (_, p, _) => CustomPaint(
          painter: _RoadPainter(session, day, valid, p),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _Pose {
  final Location anchor;
  final double angle, range;
  const _Pose(this.anchor, this.angle, this.range);

  @override
  bool operator ==(Object other) =>
      other is _Pose &&
      anchor == other.anchor &&
      angle == other.angle &&
      range == other.range;
  @override
  int get hashCode => Object.hash(anchor, angle, range);
}

class _Camera extends Tween<_Pose> {
  _Camera({required super.end});
  @override
  _Pose lerp(double t) => _Pose(
    begin!.anchor.to(end!.anchor, t),
    begin!.angle + turnDelta(begin!.angle, end!.angle) * t,
    begin!.range + (end!.range - begin!.range) * t,
  );
}

class _RoadPainter extends CustomPainter {
  final GuideSession session;
  final bool day, valid;
  final _Pose pose;
  final double progress;
  final GuideRoute route;
  final Location? marker;
  _RoadPainter(this.session, this.day, this.valid, this.pose)
    : progress = session.at,
      route = session.current,
      marker = session.off ? null : session.current.point(session.next.at);

  @override
  bool shouldRepaint(_RoadPainter old) =>
      day != old.day ||
      old.pose != pose ||
      old.progress != progress ||
      old.valid != valid ||
      old.route != route ||
      (old.marker == null) != (marker == null);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.clipRect(Offset.zero & size);
    final center = Offset(size.width * .5, size.height * .68);
    final zoom = size.height * .51 / pose.range;
    final angle = pose.angle * math.pi / 180;
    final sin = math.sin(angle), cos = math.cos(angle);
    final fx = pose.anchor.eastScale * zoom;
    Offset project(Location point) {
      final x = (point.x - pose.anchor.x) * fx,
          y = (pose.anchor.y - point.y) * 111195 * zoom;
      return center + Offset(x * cos + y * sin, -x * sin + y * cos);
    }

    final ink = day ? const Color(0xff102733) : const Color(0xffecfffc);
    final road = day ? const Color(0xff006052) : const Color(0xff53edcb);
    final amber = day ? const Color(0xffad390a) : const Color(0xffffa361);
    final surface = day ? Colors.white : const Color(0xff071217);
    final primary = route == session.original ? road : amber;
    final style = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final radius = math.min(size.width * .43, size.height * .48);
    for (final n in [.45, .72, 1.0, 1.34, 1.74]) {
      canvas.drawCircle(
        center,
        radius * n,
        style
          ..strokeWidth = 1
          ..color = ink.withValues(alpha: .1),
      );
    }
    for (var i = 0; i < 60; i++) {
      final a = i * math.pi / 30 - angle;
      final v = Offset(math.sin(a), -math.cos(a));
      final major = i % 5 == 0;
      canvas.drawLine(
        center + v * radius,
        center + v * (radius - (major ? 8 : 3)),
        style
          ..strokeWidth = major ? 2 : 1
          ..color = ink.withValues(alpha: major ? .35 : .18),
      );
    }
    void stroke(
      GuideRoute line,
      double from,
      double to,
      Color color,
      double width,
    ) {
      if (to <= from) return;
      final start = project(line.point(from));
      final path = Path()..moveTo(start.dx, start.dy);
      for (
        var i = line.segment(from) + 1;
        i < line.distances.length && line.distances[i] < to;
        i++
      ) {
        final next = project(line.path[i]);
        path.lineTo(next.dx, next.dy);
      }
      final end = project(line.point(to));
      path.lineTo(end.dx, end.dy);
      canvas.drawPath(
        path,
        style
          ..strokeWidth = width
          ..color = color,
      );
    }

    final span = math.max(pose.range * 5, 1200.0);
    if (route != session.original) {
      final near = session.returnAt;
      stroke(
        session.original,
        near - span,
        near + span,
        road.withValues(alpha: .68),
        7,
      );
    }
    final from = math.max(0.0, progress - span),
        to = math.min(progress + span, route.length);
    stroke(route, from, to, primary.withValues(alpha: .10), 28);
    stroke(route, from, to, surface, 20);
    stroke(route, from, to, ink.withValues(alpha: .28), 13);
    stroke(route, progress, to, primary, 13);
    if (marker != null && valid && !session.arrived) {
      final at = project(marker!);
      canvas.drawCircle(at, 17, Paint()..color = amber.withValues(alpha: .24));
      canvas.drawCircle(at, 10, Paint()..color = surface);
      canvas.drawCircle(at, 7, Paint()..color = amber);
    }
    if (!valid) return;
    final arrow = Path()
      ..moveTo(center.dx, center.dy - 24)
      ..lineTo(center.dx + 17, center.dy + 17)
      ..lineTo(center.dx, center.dy + 10)
      ..lineTo(center.dx - 17, center.dy + 17)
      ..close();
    canvas.drawCircle(
      center,
      34,
      Paint()..color = amber.withValues(alpha: .18),
    );
    canvas.drawPath(
      arrow,
      style
        ..strokeWidth = 10
        ..color = surface,
    );
    canvas.drawPath(
      arrow,
      style
        ..strokeWidth = 4
        ..color = ink,
    );
    canvas.drawPath(arrow, Paint()..color = amber);
  }
}
