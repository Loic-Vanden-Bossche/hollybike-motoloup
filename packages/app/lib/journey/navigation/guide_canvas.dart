import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import 'guide_pin.dart';
import 'guide_route.dart';
import 'guide_session.dart';

/// The forward view uses the route itself. It doesn't need tiles, a WebView
/// or a data connection. The arrow remains at the measured GPS position.
class GuideCanvas extends StatefulWidget {
  final GuideSession session;
  final bool day, valid;
  final List<GuidePin> pins;
  const GuideCanvas({
    super.key,
    required this.session,
    required this.day,
    required this.valid,
    this.pins = const [],
  });

  @override
  State<GuideCanvas> createState() => _GuideCanvasState();
}

typedef _Pin = ({double x, double y, String label, String kind});

int _priority(String kind) => switch (kind) {
  'traffic' || 'weather' || 'help' => 0,
  'stop' => 1,
  'lead' || 'sweep' => 2,
  _ => 3,
};

class _GuideCanvasState extends State<GuideCanvas> {
  late _Road _road = _Road(widget.session);
  final _labels = <(String, Color), TextPainter>{};

  @override
  void dispose() {
    for (final painter in _labels.values) {
      painter.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final fix = session.fix;
    final valid = widget.valid && fix != null;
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
    if (!_road.matches(session)) _road = _Road(session);
    final road = _road;
    final turn = valid && !session.off && !session.arrived
        ? session.next.at
        : null;
    // Keep the order within a priority level, e.g. nearest rider first.
    final pins = <_Pin>[
      for (var priority = 0; priority <= 3; priority++)
        for (final p in widget.pins.take(32))
          if (_priority(p.kind) == priority)
            (
              x: p.point.x,
              y: p.point.y,
              kind: p.kind,
              label: p.label.characters.take(2).toString(),
            ),
    ];
    // Reuse text layouts during camera motion, but drop departed riders.
    _labels.removeWhere((key, painter) {
      if (key.$1 == 'N' ||
          key.$1.endsWith(' m') ||
          pins.any((p) => p.label == key.$1)) {
        return false;
      }
      painter.dispose();
      return true;
    });
    return RepaintBoundary(
      child: TweenAnimationBuilder<_Pose>(
        tween: _Camera(end: pose),
        duration: reduced || !valid
            ? Duration.zero
            : const Duration(milliseconds: 620),
        curve: Curves.easeOutCubic,
        builder: (_, p, _) => CustomPaint(
          painter: _RoadPainter(
            road,
            widget.day,
            valid,
            p,
            turn,
            pins,
            _labels,
          ),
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
      anchor.x == other.anchor.x &&
      anchor.y == other.anchor.y &&
      angle == other.angle &&
      range == other.range;
  @override
  int get hashCode => Object.hash(anchor.x, anchor.y, angle, range);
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

/// Keep geometry in local metres. A camera tween transforms the same paths
/// on every frame, even when the GPX contains many thousands of samples.
class _Road {
  final GuideRoute original, route;
  final double progress, returnAt;
  late final origin = route.point(progress);
  late final east = origin.eastScale;
  late final whole = _path(route, progress - 4000, progress)
    ..extendWithPath(ahead, Offset.zero);
  late final ahead = _path(route, progress, progress + 4000);
  late final resume = _path(original, returnAt, returnAt + 4000);

  _Road(GuideSession session)
    : original = session.original,
      route = session.current,
      progress = session.at,
      returnAt = session.returnAt;

  bool matches(GuideSession session) =>
      original == session.original &&
      route == session.current &&
      progress == session.at &&
      returnAt == session.returnAt;

  Path _path(GuideRoute line, double from, double to) {
    final path = Path();
    if (from >= line.length) return path;
    double x(Location point) => (point.x - origin.x) * east;
    double y(Location point) => (origin.y - point.y) * 111195;
    final start = line.point(from);
    path.moveTo(x(start), y(start));
    final first = line.segment(from) + 1;
    final last = line.segment(to);
    final step = math.max(1, ((last - first + 1) / 1500).ceil());
    for (var i = first; i <= last; i += step) {
      final point = line.path[i];
      path.lineTo(x(point), y(point));
    }
    final end = line.point(to);
    path.lineTo(x(end), y(end));
    return path;
  }
}

const _ink = Color(0xff09202a);
const _white = Color(0xfffaffff);
const _copper = Color(0xffffa361);

class _RoadPainter extends CustomPainter {
  final _Road road;
  final bool day, valid;
  final _Pose pose;
  final double? turn;
  final List<_Pin> pins;
  final Map<(String, Color), TextPainter> labels;
  _RoadPainter(
    this.road,
    this.day,
    this.valid,
    this.pose,
    this.turn,
    this.pins,
    this.labels,
  );

  @override
  bool shouldRepaint(_RoadPainter old) =>
      day != old.day ||
      old.pose != pose ||
      old.valid != valid ||
      old.road != road ||
      old.turn != turn ||
      !listEquals(old.pins, pins);

  late final _fill = Paint();
  late final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  Paint _stroke(Color color, double width) => _line
    ..strokeWidth = width
    ..color = color;

  void _dot(Canvas canvas, Offset at, double radius, Color color) =>
      canvas.drawCircle(at, radius, _fill..color = color);

  void _text(
    Canvas canvas,
    Offset at,
    String text,
    Color color,
    double maxWidth,
  ) {
    final label = labels.putIfAbsent(
      (text, color),
      () => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
            fontWeight: FontWeight.w800,
            height: 1,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(),
    );
    canvas.save();
    canvas.translate(at.dx, at.dy);
    if (label.width > maxWidth) canvas.scale(maxWidth / label.width);
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    canvas.clipRect(bounds);
    final center = Offset(size.width * .5, size.height * .68);
    final zoom = size.height * .51 / pose.range;
    final angle = pose.angle * math.pi / 180;
    final sin = math.sin(angle), cos = math.cos(angle);
    final fx = pose.anchor.eastScale * zoom;
    Offset project(double lon, double lat) {
      final x = (lon - pose.anchor.x) * fx,
          y = (pose.anchor.y - lat) * 111195 * zoom;
      return center + Offset(x * cos + y * sin, -x * sin + y * cos);
    }

    final ink = day ? _ink : _white;
    final route = day ? const Color(0xff006052) : const Color(0xff53edcb);
    final surface = day ? _white : const Color(0xff071217);
    final link = road.route != road.original;
    final background = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: day
          ? const [Color(0xfff4f8e9), Color(0xffdcefe5), Color(0xffc1e3dc)]
          : const [Color(0xff183c3b), Color(0xff102b33), Color(0xff07171f)],
    );
    canvas.drawRect(bounds, Paint()..shader = background.createShader(bounds));
    final radius = math.min(size.width * .43, size.height * .48);
    for (final n in const [.48, 1.0, 1.52, 2.04]) {
      canvas.drawCircle(
        center,
        radius * n,
        _stroke(ink.withValues(alpha: n == 1 ? .17 : .09), 1),
      );
    }
    for (var i = 0; i < 48; i++) {
      final a = i * math.pi / 24 - angle;
      final v = Offset(math.sin(a), -math.cos(a));
      final major = i % 4 == 0;
      canvas.drawLine(
        center + v * radius,
        center + v * (radius - (major ? 8 : 3)),
        _stroke(ink.withValues(alpha: major ? .32 : .15), major ? 2 : 1),
      );
    }

    final origin = project(road.origin.x, road.origin.y);
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.rotate(-angle);
    canvas.scale(fx / road.east, zoom);
    if (link) {
      canvas.drawPath(
        road.resume,
        _stroke(route.withValues(alpha: .75), 7 / zoom),
      );
    }
    final width = size.height < 210 ? 8.0 : 10.0;
    canvas.drawPath(
      road.whole,
      _stroke(route.withValues(alpha: .12), (width + 13) / zoom),
    );
    canvas.drawPath(road.whole, _stroke(surface, (width + 5) / zoom));
    canvas.drawPath(
      road.whole,
      _stroke(
        day ? const Color(0xff799392) : const Color(0xff607483),
        width / zoom,
      ),
    );
    final ahead = link ? (day ? const Color(0xffad390a) : _copper) : route;
    canvas.drawPath(road.ahead, _stroke(ahead, width / zoom));
    canvas.restore();

    final taken = <Rect>[];
    if (size.height >= 115 && size.width >= 215) {
      const compass = Offset(29, 29);
      taken.add(Rect.fromCircle(center: compass, radius: 21));
      _dot(canvas, compass, 19, surface);
      canvas.drawCircle(compass, 19, _stroke(ink.withValues(alpha: .16), 1));
      _text(canvas, compass, 'N', ink, 11);
      canvas.save();
      canvas.translate(compass.dx, compass.dy);
      canvas.rotate(-angle);
      canvas.drawPath(
        Path()
          ..moveTo(0, -17)
          ..lineTo(4, -9)
          ..lineTo(-4, -9)
          ..close(),
        _fill..color = day ? const Color(0xffad390a) : _copper,
      );
      canvas.restore();

      final meters = const [
        500,
        250,
        200,
        100,
        50,
        25,
        20,
      ].firstWhere((m) => m * zoom <= 66, orElse: () => 10);
      final length = meters * zoom;
      final scale = Rect.fromLTWH(
        10,
        size.height - 42,
        math.max(58.0, length + 18),
        32,
      );
      taken.add(scale.inflate(2));
      canvas.drawRRect(
        RRect.fromRectAndRadius(scale, const Radius.circular(10)),
        _fill..color = surface,
      );
      _text(canvas, scale.center - const Offset(0, 5), '$meters m', ink, 46);
      final a = scale.center + Offset(-length / 2, 5);
      final b = scale.center + Offset(length / 2, 5);
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(a.dx, a.dy + 4)
          ..lineTo(b.dx, b.dy + 4)
          ..lineTo(b.dx, b.dy),
        _stroke(ink, 1.8),
      );
    }

    Offset? marker;
    if (turn != null) {
      final location = road.route.point(turn!);
      marker = project(location.x, location.y);
      _dot(canvas, marker, 14, const Color(0x66ffa361));
      _dot(canvas, marker, 9, _ink);
      _dot(canvas, marker, 6, _copper);
    }
    for (final pin in pins) {
      final point = project(pin.x, pin.y);
      if (!bounds.contains(point) || size.shortestSide < 50) continue;
      // Preserve the actual position with a leader line when a badge would
      // cover the rider, the next turn or the rounded edge of the viewport.
      var at = Offset(
        point.dx.clamp(19, size.width - 19).toDouble(),
        point.dy.clamp(24, size.height - 24).toDouble(),
      );
      if (marker != null && (at - marker).distanceSquared < 30 * 30) {
        final shift = marker.dx < center.dx ? -34.0 : 34.0;
        final out = marker.dx + shift;
        at = Offset(
          out < 19 || out > size.width - 19 ? marker.dx - shift : out,
          at.dy,
        );
      }
      if (valid && (at - center).distanceSquared < 44 * 44) {
        final shift = at.dx < center.dx ? -46.0 : 46.0;
        at = Offset(center.dx + shift, at.dy);
        if (marker != null && (at - marker).distanceSquared < 30 * 30) {
          at = Offset(center.dx - shift, at.dy);
        }
      }
      final badge = Rect.fromCenter(
        center: at,
        width: 34,
        height: _priority(pin.kind) == 2 ? 46 : 34,
      );
      if (taken.any(badge.overlaps)) continue;
      taken.add(badge);
      _pin(canvas, pin, point, at);
    }

    if (!valid) return;
    final arrow = Path()
      ..moveTo(center.dx, center.dy - 20)
      ..lineTo(center.dx + 15, center.dy + 15)
      ..lineTo(center.dx, center.dy + 9)
      ..lineTo(center.dx - 15, center.dy + 15)
      ..close();
    _dot(canvas, center, 30, const Color(0x40ff9d50));
    canvas.drawPath(arrow, _stroke(_white, 9));
    canvas.drawPath(arrow, _stroke(_ink, 4));
    canvas.drawPath(arrow, _fill..color = _copper);
  }

  void _pin(Canvas canvas, _Pin pin, Offset point, Offset at) {
    final color = switch (_priority(pin.kind)) {
      0 => const Color(0xffbc3049),
      1 || 2 => _copper,
      _ => const Color(0xff60f2d2),
    };
    if (point != at) {
      canvas.drawLine(point, at, _stroke(_ink, 3));
      _dot(canvas, point, 4, color);
    }
    _dot(canvas, at, 16, _ink);
    _dot(canvas, at, 14, _white);
    _dot(canvas, at, 12.5, color);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    switch (pin.kind) {
      case 'weather':
        canvas.drawPath(
          Path()
            ..moveTo(4, -10)
            ..lineTo(-7, 2)
            ..lineTo(-1, 2)
            ..lineTo(-4, 10)
            ..lineTo(7, -3)
            ..lineTo(1, -3)
            ..close(),
          _fill..color = _white,
        );
      case 'stop':
        for (final x in const [-3.25, 3.25]) {
          canvas.drawLine(Offset(x, -5), Offset(x, 5), _stroke(_ink, 3.5));
        }
      case 'help':
        canvas.drawLine(
          const Offset(-5, 0),
          const Offset(5, 0),
          _stroke(_white, 4),
        );
        canvas.drawLine(
          const Offset(0, -5),
          const Offset(0, 5),
          _stroke(_white, 4),
        );
      case 'traffic':
        canvas.drawLine(
          const Offset(0, -7),
          const Offset(0, 1),
          _stroke(_white, 4),
        );
        _dot(canvas, const Offset(0, 7), 2.2, _white);
      default:
        _text(canvas, Offset.zero, pin.label, _ink, 21);
        if (pin.kind == 'lead' || pin.kind == 'sweep') {
          final d = pin.kind == 'lead' ? -1.0 : 1.0;
          final chevron = Path()
            ..moveTo(-7, d * 14)
            ..lineTo(0, d * 20)
            ..lineTo(7, d * 14);
          canvas.drawPath(chevron, _stroke(_ink, 6));
          canvas.drawPath(chevron, _stroke(_copper, 3));
        }
    }
    canvas.restore();
  }
}
