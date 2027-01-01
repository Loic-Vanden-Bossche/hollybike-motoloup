import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'guide_icon.dart';
import 'guide_pin.dart';
import 'guide_route.dart';
import 'guide_session.dart';

/// The forward view uses the route itself. It doesn't need tiles, a WebView
/// or a data connection. The camera target is shared with the street view.
class GuideCanvas extends StatefulWidget {
  final GuideSession session;
  final ColorScheme? clubColors;
  final bool day, valid;
  final EdgeInsets insets;
  final List<GuidePin> pins;
  const GuideCanvas({
    super.key,
    required this.session,
    this.clubColors,
    required this.day,
    required this.valid,
    this.insets = EdgeInsets.zero,
    this.pins = const [],
  });

  @override
  State<GuideCanvas> createState() => _GuideCanvasState();
}

typedef _Pin = ({double x, double y, String label, String kind});
typedef _Turn = ({double x, double y, TextPainter glyph});

int _priority(String kind) => switch (kind) {
  'traffic' || 'weather' || 'help' => 0,
  'stop' || 'fuel' => 1,
  'lead' || 'sweep' => 2,
  _ => 3,
};

class _GuideCanvasState extends State<GuideCanvas> {
  late _Road _road = _Road(widget.session);
  GuideCamera? _previous;
  bool _wasValid = false;
  final _labels = <(String, Color), TextPainter>{};
  final _arrows = <Direction, TextPainter>{};

  @override
  void didUpdateWidget(GuideCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.clubColors != oldWidget.clubColors) {
      for (final painter in _labels.values.followedBy(_arrows.values)) {
        painter.dispose();
      }
      _labels.clear();
      _arrows.clear();
    }
  }

  _Turn _turn(GuideSession session) {
    final cue = session.next;
    final point = session.current.point(cue.at);
    final glyph = _arrows.putIfAbsent(cue.direction, () {
      final icon = guideIcon(cue.direction);
      return TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: 28,
            height: 1,
            color: widget.clubColors?.onCopper ?? const Color(0xff09202a),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    });
    return (x: point.x, y: point.y, glyph: glyph);
  }

  @override
  void dispose() {
    for (final painter in _labels.values.followedBy(_arrows.values)) {
      painter.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final valid =
        widget.valid && !session.awaitingFix && !session.checkingDirection;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final camera = session.camera(valid: valid);
    final pose = _Pose(camera.center, camera.heading, camera.range);
    final previous = _previous;
    final ease =
        !reduced &&
        valid &&
        _wasValid &&
        previous != null &&
        previous.approach == null &&
        camera.approach == null &&
        previous.aligned == camera.aligned &&
        _road.route == session.current &&
        previous.center.distance(camera.center) <= 60 &&
        turnDelta(previous.heading, camera.heading).abs() <= 35;
    _previous = camera;
    _wasValid = valid;
    if (!_road.matches(session)) _road = _Road(session);
    final road = _road;
    final turn = valid && !session.off && !session.arrived
        ? _turn(session)
        : null;
    // Keep the order within a priority level, e.g. nearest rider first.
    final pins = <_Pin>[
      for (var priority = 0; priority <= 3; priority++)
        for (final p in widget.pins.take(32))
          if (_priority(p.kind) == priority)
            (x: p.point.x, y: p.point.y, kind: p.kind, label: p.mapLabel),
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
        duration: ease ? const Duration(milliseconds: 620) : Duration.zero,
        curve: Curves.easeOutCubic,
        builder: (_, p, _) => CustomPaint(
          painter: _RoadPainter(
            road,
            widget.day,
            valid,
            widget.insets,
            p,
            camera.approach,
            turn,
            pins,
            _labels,
            widget.clubColors,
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
    : original = session.itinerary,
      route = session.current,
      progress = session.at,
      returnAt = session.returnAt;

  bool matches(GuideSession session) =>
      original == session.itinerary &&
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

class _RoadPainter extends CustomPainter {
  final _Road road;
  final bool day, valid;
  final EdgeInsets insets;
  final _Pose pose;
  final Location? approach;
  final _Turn? turn;
  final List<_Pin> pins;
  final Map<(String, Color), TextPainter> labels;
  final ColorScheme? clubColors;
  _RoadPainter(
    this.road,
    this.day,
    this.valid,
    this.insets,
    this.pose,
    this.approach,
    this.turn,
    this.pins,
    this.labels,
    this.clubColors,
  );

  @override
  bool shouldRepaint(_RoadPainter old) =>
      day != old.day ||
      old.clubColors != clubColors ||
      old.insets != insets ||
      old.pose != pose ||
      old.approach != approach ||
      old.valid != valid ||
      old.road != road ||
      old.turn != turn ||
      !listEquals(old.pins, pins);

  Color get _ink => clubColors?.onCopper ?? const Color(0xff09202a);
  Color get _white => clubColors?.onPrimary ?? const Color(0xfffaffff);
  Color get _copper => clubColors?.copper ?? const Color(0xffffa361);
  Color get _action =>
      clubColors?.copper ?? (day ? const Color(0xffad390a) : _copper);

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

  TextPainter _label(String text, Color color) => labels.putIfAbsent(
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

  void _text(
    Canvas canvas,
    Offset at,
    String text,
    Color color,
    double maxWidth,
  ) {
    final label = _label(text, color);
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
    // The full surface remains visible around and behind the floating controls.
    // Camera and marker placement use only the unobstructed part of the map.
    final view = insets.deflateRect(bounds);
    if (view.isEmpty) return;
    final center = Offset(view.center.dx, view.top + view.height * .68);
    final forward = math.min(
      view.height * .51,
      math.max(1.0, center.dy - view.top - 23),
    );
    final zoom = approach == null
        ? forward / pose.range
        : math.min(
            forward / pose.range,
            math.max(1.0, math.min(view.width / 2, view.height * .32) - 16) /
                35,
          );
    final angle = pose.angle * math.pi / 180;
    final sin = math.sin(angle), cos = math.cos(angle);
    final fx = pose.anchor.eastScale * zoom;
    Offset project(double lon, double lat) {
      final x = (lon - pose.anchor.x) * fx,
          y = (pose.anchor.y - lat) * 111195 * zoom;
      return center + Offset(x * cos + y * sin, -x * sin + y * cos);
    }

    final ink = clubColors?.onPrimary ?? (day ? _ink : _white);
    // Use the contrast-checked accent, never the raw club button color.
    final route =
        clubColors?.secondary ??
        (day ? const Color(0xff006052) : const Color(0xff53edcb));
    final surface =
        clubColors?.primary ?? (day ? _white : const Color(0xff071217));
    final link = road.route != road.original;
    final background = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: clubColors != null
          ? [
              Color.lerp(surface, route, .21)!,
              clubColors!.primaryContainer,
              surface,
            ]
          : day
          ? const [Color(0xfff4f8e9), Color(0xffdcefe5), Color(0xffc1e3dc)]
          : const [Color(0xff183c3b), Color(0xff102b33), Color(0xff07171f)],
    );
    canvas.drawRect(bounds, Paint()..shader = background.createShader(bounds));
    final radius = math.min(view.width * .43, view.height * .48);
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
    final width = view.height < 210 ? 8.0 : 10.0;
    canvas.drawPath(
      road.whole,
      _stroke(route.withValues(alpha: .12), (width + 13) / zoom),
    );
    canvas.drawPath(road.whole, _stroke(surface, (width + 5) / zoom));
    canvas.drawPath(
      road.whole,
      _stroke(
        clubColors?.outlineVariant ??
            (day ? const Color(0xff799392) : const Color(0xff607483)),
        width / zoom,
      ),
    );
    final ahead = link ? _action : route;
    canvas.drawPath(road.ahead, _stroke(ahead, width / zoom));
    canvas.restore();

    final gps = approach == null ? null : project(approach!.x, approach!.y);
    final taken = <Rect>[
      if (valid) Rect.fromCircle(center: center, radius: 25),
      if (gps != null) Rect.fromCircle(center: gps, radius: 16),
    ];
    bool reserve(Rect area) {
      if (taken.any(area.overlaps)) return false;
      taken.add(area);
      return true;
    }

    // The turn stays at its true location. When the GPS arrow reaches it, the
    // arrow takes over and the direction remains in the floating instruction.
    (Offset, TextPainter)? marker;
    if (turn case final cue?) {
      final at = project(cue.x, cue.y);
      if (view.deflate(20).contains(at) &&
          reserve(Rect.fromCircle(center: at, radius: 21))) {
        marker = (at, cue.glyph);
      }
    }

    // Draw leader lines first, so a nearby badge never crosses out another
    // rider's initials. Alerts and the crew take precedence over the scale.
    final placed = <(_Pin, Offset)>[];
    for (final pin in pins) {
      final point = project(pin.x, pin.y);
      if (!view.contains(point)) continue;
      final height = _priority(pin.kind) == 2 ? 48.0 : 36.0;
      final safe = EdgeInsets.symmetric(
        horizontal: 18,
        vertical: height / 2,
      ).deflateRect(view);
      if (safe.isEmpty) continue;
      final y = point.dy.clamp(safe.top, safe.bottom).toDouble();
      final shift = point.dx < center.dx ? -46.0 : 46.0;
      for (final dx in [0.0, shift, -shift]) {
        final x = (point.dx + dx).clamp(safe.left, safe.right).toDouble();
        final at = Offset(x, y);
        if (!reserve(Rect.fromCenter(center: at, width: 36, height: height))) {
          continue;
        }
        if (at != point) {
          canvas.drawLine(point, at, _stroke(_ink, 3));
          _dot(canvas, point, 4, _pinColor(pin));
        }
        placed.add((pin, at));
        break;
      }
    }
    for (final (pin, at) in placed) {
      _pin(canvas, pin, at);
    }
    if (marker case (final at, final glyph)) {
      _dot(canvas, at, 20, _ink);
      _dot(canvas, at, 18, _white);
      _dot(canvas, at, 16, _copper);
      glyph.paint(canvas, at - Offset(glyph.width / 2, glyph.height / 2));
    }

    // Give the nearest visible warning a caption only after all markers
    // have claimed their positions. Never hide another rider to fit text.
    for (final (pin, at) in placed) {
      if (pin.label.isEmpty || pin.kind != 'traffic' && pin.kind != 'weather') {
        continue;
      }
      final width = _label(pin.label, ink).width + 20;
      for (final x in [at.dx + 20, at.dx - 20 - width]) {
        final box = Rect.fromLTWH(x, at.dy - 13, width, 26);
        if (!view.contains(box.topLeft) ||
            !view.contains(box.bottomRight) ||
            !reserve(box.inflate(2))) {
          continue;
        }
        final pill = RRect.fromRectAndRadius(box, const Radius.circular(13));
        canvas.drawRRect(pill, _fill..color = surface);
        canvas.drawRRect(pill, _stroke(ink.withValues(alpha: .25), 1));
        _text(canvas, box.center, pin.label, ink, width - 18);
        break;
      }
      break;
    }
    if (view.height >= 115 && view.width >= 215) {
      _instruments(canvas, view, zoom, angle, surface, ink, reserve);
    }

    if (!valid) return;
    if (gps != null) {
      final fix = clubColors?.copper ?? const Color(0xff1673e6);
      final rim = clubColors?.onSecondary ?? _white;
      _dot(canvas, center, 11, rim);
      _dot(canvas, center, 9, clubColors?.secondary ?? const Color(0xff006052));
      _dot(canvas, center, 3, rim);
      _dot(canvas, gps, 16, fix.withAlpha(64));
      _dot(canvas, gps, 9, clubColors?.onCopper ?? _white);
      _dot(canvas, gps, 7, fix);
      return;
    }
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(
      math.min(1.0, math.min(view.width / 60, view.height * .32 / 30)),
    );
    final arrow = Path()
      ..moveTo(0, -20)
      ..lineTo(15, 15)
      ..lineTo(0, 9)
      ..lineTo(-15, 15)
      ..close();
    _dot(
      canvas,
      Offset.zero,
      30,
      clubColors?.copper.withAlpha(64) ?? const Color(0x40ff9d50),
    );
    canvas.drawPath(arrow, _stroke(_white, 9));
    canvas.drawPath(arrow, _stroke(_ink, 4));
    canvas.drawPath(arrow, _fill..color = _copper);
    canvas.restore();
  }

  void _instruments(
    Canvas canvas,
    Rect view,
    double zoom,
    double angle,
    Color surface,
    Color ink,
    bool Function(Rect) reserve,
  ) {
    final compass = view.topLeft + const Offset(29, 29);
    if (reserve(Rect.fromCircle(center: compass, radius: 21))) {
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
        _fill..color = _action,
      );
      canvas.restore();
    }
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
      view.left + 10,
      view.bottom - 42,
      math.max(58.0, length + 18),
      32,
    );
    if (!reserve(scale.inflate(2))) return;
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

  Color _pinColor(_Pin pin) => switch (_priority(pin.kind)) {
    0 => clubColors?.error ?? const Color(0xffbc3049),
    1 || 2 => _copper,
    _ => clubColors?.secondary ?? const Color(0xff60f2d2),
  };

  void _pin(Canvas canvas, _Pin pin, Offset at) {
    final color = _pinColor(pin);
    final alertInk = clubColors?.onError ?? _white;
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
          _fill..color = alertInk,
        );
      case 'fuel':
      case 'station':
        canvas.drawRect(const Rect.fromLTWH(-7, 6, 12, 2), _fill..color = _ink);
        canvas.drawRect(const Rect.fromLTWH(-6, -7, 9, 14), _fill);
        canvas.drawRect(
          const Rect.fromLTWH(-4, -5, 5, 4),
          _fill..color = color,
        );
        canvas.drawPath(
          Path()
            ..moveTo(2, 1)
            ..lineTo(6, 5)
            ..lineTo(7, 4)
            ..lineTo(7, -3)
            ..lineTo(5, -5),
          _stroke(_ink, 2),
        );
      case 'stop':
        for (final x in const [-3.25, 3.25]) {
          canvas.drawLine(Offset(x, -5), Offset(x, 5), _stroke(_ink, 3.5));
        }
      case 'help':
        canvas.drawLine(
          const Offset(-5, 0),
          const Offset(5, 0),
          _stroke(alertInk, 4),
        );
        canvas.drawLine(
          const Offset(0, -5),
          const Offset(0, 5),
          _stroke(alertInk, 4),
        );
      case 'traffic':
        canvas.drawLine(
          const Offset(0, -7),
          const Offset(0, 1),
          _stroke(alertInk, 4),
        );
        _dot(canvas, const Offset(0, 7), 2.2, alertInk);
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
