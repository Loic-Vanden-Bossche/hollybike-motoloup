import 'dart:math' as math;

import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'departure_weather.dart';

/// A short sequence on arrival, then a still illustration. No permanent
/// ticker while the rider reads the list, and no widget rebuild per frame.
class HomeLandscape extends StatefulWidget {
  final DateTime now;
  final Sky sky;
  const HomeLandscape({super.key, required this.now, required this.sky});

  @override
  State<HomeLandscape> createState() => _HomeLandscapeState();
}

class _HomeLandscapeState extends State<HomeLandscape>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );
  bool _animated = false;
  _Panorama? _previous;
  _Paints? _paints;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = Theme.of(context).colorScheme;
    final paints = c.isClub
        ? (
            accent: HSLColor.fromColor(c.secondary),
            action: HSLColor.fromColor(c.copper),
          )
        : null;
    // Never cross-fade through a previous club’s colors.
    if (_paints != paints) _previous = null;
    _paints = paints;
    final animate =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (_animated == animate) return;
    _animated = animate;
    if (animate) {
      if (!_animation.isCompleted) _animation.forward();
    } else {
      _previous = null;
      _animation.value = 1;
    }
  }

  @override
  void didUpdateWidget(HomeLandscape oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_animated &&
        (oldWidget.sky != widget.sky ||
            _light(oldWidget.now) != _light(widget.now))) {
      // Freeze just the outgoing frame. The new sky uses the same clock, so
      // the route keeps drawing continuously when the forecast arrives.
      _previous = _Panorama(
        oldWidget.now,
        oldWidget.sky,
        _paints,
        AlwaysStoppedAnimation(_animation.value),
      );
    }
  }

  static int _light(DateTime now) => switch (now.hour) {
    < 6 || >= 21 => 0,
    < 9 || >= 17 => 1,
    _ => 2,
  };

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AspectRatio(
      aspectRatio: 360 / 150,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _Panorama(
              widget.now,
              widget.sky,
              _paints,
              _animated ? _animation : kAlwaysCompleteAnimation,
            ),
          ),
          if (_previous case final previous?)
            TweenAnimationBuilder<double>(
              key: ObjectKey(previous),
              tween: Tween(begin: 1, end: 0),
              duration: const Duration(milliseconds: 460),
              curve: Curves.easeInOut,
              onEnd: () => setState(() => _previous = null),
              builder: (_, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: RepaintBoundary(child: CustomPaint(painter: previous)),
            ),
        ],
      ),
    ),
  );
}

typedef _Paints = ({HSLColor accent, HSLColor action});

class _Panorama extends CustomPainter {
  final DateTime clock;
  final Sky sky;
  final _Paints? paints;
  final Animation<double> motion;
  _Panorama(this.clock, this.sky, this.paints, this.motion)
    : super(repaint: motion);

  @override
  bool shouldRepaint(_Panorama old) =>
      clock.hour != old.clock.hour ||
      clock.month != old.clock.month ||
      sky != old.sky ||
      paints != old.paints ||
      motion != old.motion;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 150);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 360, 150));
    _Scene(canvas, clock, sky, paints, motion.value).paint();
    canvas.restore();
  }
}

class _Scene {
  final Canvas c;
  final DateTime now;
  final Sky sky;
  final double t;
  final _Paints? paints;
  _Scene(this.c, this.now, this.sky, this.paints, this.t);

  // The time of day controls light and depth, the club controls both hues.
  Color accent(int original, double lightness) =>
      paints?.accent.withLightness(lightness).toColor() ?? Color(original);
  Color action(int original, double lightness) =>
      paints?.action.withLightness(lightness).toColor() ?? Color(original);
  late final night = now.hour < 6 || now.hour >= 21;
  late final gold = !night && (now.hour < 9 || now.hour >= 17);
  late final winter = now.month <= 2 || now.month == 12;
  late final autumn = now.month >= 9 && now.month <= 11;
  late final spring = now.month >= 3 && now.month <= 5;
  late final wet = sky == Sky.rain || sky == Sky.storm;
  late final gray = wet || sky == Sky.mist || sky == Sky.snow;
  late final sun = night ? action(0xffedfcff, .97) : action(0xffffefb9, .92);
  late final horizon = night
      ? accent(0xff6289ab, .56)
      : gray
      ? accent(0xffd9e8e4, .88)
      : gold
      ? action(0xffffbc81, .75)
      : action(0xffffecc9, .89);
  late final summit = night
      ? accent(0xff233f61, .26)
      : gray
      ? accent(0xff507580, .36)
      : gold
      ? accent(0xff745370, .39)
      : accent(0xff3f8494, .44);
  late final snow = night
      ? accent(0xffafcfe0, .84)
      : gold
      ? action(0xffffe0b0, .90)
      : accent(0xffe6f4f3, .96);
  late final foliage = autumn
      ? action(0xffbd633d, .43)
      : winter
      ? accent(0xff417584, .42)
      : spring
      ? accent(0xff50a382, .52)
      : accent(0xff228577, .38);
  late final ink = accent(0xff071823, .075);
  late final trailColor = accent(0xff58f5cf, .73);
  late final warm = action(0xffffab63, .67);

  void shape(Color color, List<double> points) {
    final path = Path()..moveTo(points[0], points[1]);
    for (var i = 2; i < points.length; i += 2) {
      path.lineTo(points[i], points[i + 1]);
    }
    c.drawPath(path..close(), Paint()..color = color);
  }

  void line(
    Color color,
    double x,
    double y,
    double x2,
    double y2,
    double width,
  ) {
    c.drawLine(
      Offset(x, y),
      Offset(x2, y2),
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  void dot(Color color, double x, double y, double r) =>
      c.drawCircle(Offset(x, y), r, Paint()..color = color);

  void band(double y, double height, Color a, Color b) {
    final box = Rect.fromLTWH(0, y, 360, height);
    c.drawRect(
      box,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [a, b],
        ).createShader(box),
    );
  }

  void paint() {
    band(
      0,
      105,
      night
          ? accent(0xff061d38, .11)
          : gray
          ? accent(0xff3a596e, .35)
          : gold
          ? accent(0xff536791, .42)
          : accent(0xff378fc1, .52),
      horizon,
    );
    final sunX = night
        ? 218.0
        : gold
        ? 193.0
        : 209.0;
    final sunY =
        (night
            ? 29.0
            : gold
            ? 59.0
            : 35.0) +
        9 * math.pow(1 - t, 3);
    if (night && !gray) {
      for (var i = 0; i < 42; i++) {
        dot(
          sun.withValues(alpha: .5 + .34 * math.sin(11 * t + i)),
          (i * 89.2) % 360,
          (i * i * 13.8) % 61,
          .38 + i % 3 * .15,
        );
      }
    }
    if (!gray) {
      final glow = Rect.fromCircle(center: Offset(sunX, sunY), radius: 71);
      c.drawOval(
        glow,
        Paint()
          ..shader = RadialGradient(
            colors: [
              sun.withValues(alpha: night ? 0.35 : .7),
              sun.withValues(alpha: 0),
            ],
          ).createShader(glow),
      );
      dot(sun, sunX, sunY, night ? 10 : 17);
      if (night) dot(accent(0xff26476b, .25), sunX + 4, sunY - 3, 8.5);
    }
    for (
      var i = 0;
      i <
          (gray
              ? 10
              : sky == Sky.cloud
              ? 7
              : 3);
      i++
    ) {
      final x = (i * 111) % 410 - 57 + t * (i.isEven ? 33.0 : 21.0);
      final y = 20.0 + (i * 17) % 47;
      final tone = (wet ? summit : snow).withValues(
        alpha: night
            ? 0.16
            : gray
            ? 0.50
            : .42,
      );
      c.drawPath(
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x + 19, y - 6, x + 28, y - 4)
          ..quadraticBezierTo(x + 39, y - (gray ? 23 : 12), x + 56, y - 5)
          ..lineTo(x + 90, y + 1)
          ..close(),
        Paint()..color = tone,
      );
      line(tone, x + 50, y + 5, x + 101, y + 4, 1);
    }
    final far = Color.lerp(horizon, summit, .5)!;
    shape(far, [
      0,
      68,
      29,
      44,
      51,
      59,
      80,
      40,
      107,
      61,
      136,
      47,
      146,
      52,
      162,
      43,
      188,
      71,
      208,
      62,
      227,
      66,
      253,
      41,
      285,
      58,
      306,
      39,
      360,
      78,
      360,
      109,
      0,
      109,
    ]);
    shape(summit, [
      0,
      72,
      48,
      53,
      64,
      59,
      111,
      24,
      128,
      45,
      138,
      41,
      156,
      62,
      201,
      87,
      236,
      63,
      255,
      52,
      274,
      29,
      290,
      43,
      300,
      40,
      324,
      64,
      360,
      55,
      360,
      112,
      0,
      112,
    ]);
    final lit = Color.lerp(summit, horizon, .42)!;
    shape(lit, [
      111,
      24,
      108,
      49,
      82,
      72,
      129,
      50,
      154,
      73,
      202,
      87,
      156,
      62,
      138,
      41,
      128,
      45,
    ]);
    shape(lit, [
      274,
      29,
      251,
      73,
      265,
      59,
      268,
      69,
      232,
      88,
      206,
      88,
      241,
      61,
      255,
      52,
    ]);
    final cap = winter || sky == Sky.snow ? 1.0 : .52;
    shape(snow, [
      111,
      24,
      111 - 32 * cap,
      24 + 24 * cap,
      106,
      36,
      111,
      39,
      117,
      43,
      115,
      34,
      111 + 22 * cap,
      24 + 27 * cap,
    ]);
    shape(snow, [
      274,
      29,
      274 - 19 * cap,
      29 + 23 * cap,
      271,
      39,
      273,
      44,
      276,
      36,
      274 + 18 * cap,
      29 + 16 * cap,
    ]);
    if (winter) {
      shape(snow.withValues(alpha: .67), [138, 41, 128, 53, 137, 48, 152, 59]);
      shape(snow.withValues(alpha: .62), [80, 40, 68, 50, 78, 45, 87, 46]);
    }
    band(
      75,
      24,
      horizon.withValues(alpha: 0),
      horizon.withValues(alpha: sky == Sky.mist ? 0.95 : .48),
    );
    band(
      93,
      39,
      Color.lerp(horizon, trailColor, .19)!,
      Color.lerp(summit, ink, .5)!,
    );
    for (var i = 0; i < 24; i++) {
      final x = (i * 89.0) % 276 + 6 * math.sin(t * 7 + i);
      final y = 94 + (i * 6.6) % 29;
      line(sun.withValues(alpha: .32), x, y, x + 7 + i % 8, y, .85);
    }
    final hills = Color.lerp(foliage, ink, night ? 0.65 : .28)!;
    shape(hills, [0, 59, 57, 65, 123, 91, 157, 96, 98, 97, 48, 112, 0, 115]);
    shape(hills, [360, 43, 302, 61, 232, 85, 179, 93, 260, 96, 360, 110]);
    for (var i = 0; i < 44; i++) {
      final x = i * 8.6;
      final y = 97 - (x - 170).abs() * .18;
      pine(x, y, 6 + (i * 9) % 10.0, hills);
    }
    final bank = Color.lerp(foliage, ink, night ? 0.8 : .48)!;
    shape(bank, [
      0,
      74,
      40,
      86,
      86,
      110,
      161,
      116,
      224,
      91,
      286,
      88,
      360,
      77,
      360,
      150,
      0,
      150,
    ]);
    for (var i = 0; i < 20; i++) {
      final left = i.isEven;
      final x = left ? i * 4.4 : 360 - i * 5.7;
      pine(x, left ? 96 + i * 1.35 : 92 + i * .26, (20 - i) * 1.45 + 12, bank);
    }
    if (sky == Sky.mist) {
      band(
        50,
        72,
        horizon.withValues(alpha: 0),
        horizon.withValues(alpha: .52),
      );
    }
    road();
    bike();
    for (final x in [3.0, 23.0, 351.0, 365.0]) {
      pine(x, 129, x == 23 ? 64 : 91, ink);
    }
    if (spring || autumn) {
      for (var i = 0; i < 28; i++) {
        dot(
          (spring ? action(0xffffc1bb, .8) : warm).withValues(alpha: .83),
          (i * 37.0) % 75,
          122 + (i * 17.0) % 23,
          .7 + i % 3 * .36,
        );
      }
    }
    if (wet || sky == Sky.snow) {
      for (var i = 0; i < 100; i++) {
        final y = (i * 73.0 + t * (wet ? 670 : 180)) % 164 - 7;
        final x = (i * i * 3.13 + 7 * math.sin(i + 5 * t) - y * .17) % 362;
        if (wet) {
          line(snow.withValues(alpha: .46), x, y, x - 1.6, y + 6.6, .65);
        } else {
          dot(sun.withValues(alpha: .82), x, y, .6 + i % 4 * .4);
        }
      }
    }
    band(124, 26, ink.withValues(alpha: 0), ink.withValues(alpha: .56));
  }

  void pine(double x, double y, double h, Color color) {
    line(color, x, y, x, y - h * .64, h * .047);
    for (var i = 0; i < 3; i++) {
      final w = h * (.12 + i * .036);
      final top = y - h * (1 - i * .20);
      shape(color, [
        x,
        top,
        x - w,
        top + h * .42,
        x,
        top + h * .36,
        x + w,
        top + h * .42,
      ]);
      if (winter) {
        shape(snow.withValues(alpha: .48), [
          x,
          top,
          x - w,
          top + h * .42,
          x,
          top + h * .19,
        ]);
      }
    }
  }

  void road() {
    final ground = Color.lerp(ink, foliage, .28)!;
    shape(ground, [
      0,
      112,
      118,
      116,
      188,
      111,
      258,
      94,
      360,
      85,
      360,
      150,
      0,
      150,
    ]);
    final road = Path()
      ..moveTo(227, 95)
      ..cubicTo(158, 105, 207, 110, 145, 115)
      ..cubicTo(80, 121, 55, 131, 43, 150)
      ..lineTo(265, 151)
      ..cubicTo(236, 122, 110, 131, 153, 119)
      ..cubicTo(223, 109, 165, 106, 227, 95)
      ..close();
    c.drawPath(road, Paint()..color = Color.lerp(summit, ink, .59)!);
    final trail = Path()
      ..moveTo(101, 157)
      ..cubicTo(87, 123, 167, 122, 180, 111)
      ..cubicTo(188, 104, 161, 105, 227, 95);
    final metric = trail.computeMetrics().single;
    final distance =
        metric.length * Curves.easeInOutCubic.transform((t * 2.7).clamp(0, 1));
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    c.drawPath(
      trail,
      stroke
        ..strokeWidth = 1.5
        ..color = accent(0xffb7e1e4, .81).withAlpha(100),
    );
    c.drawPath(
      metric.extractPath(0, distance),
      stroke
        ..strokeWidth = 2
        ..color = trailColor,
    );
    final tip = metric.getTangentForOffset(distance)!.position;
    dot(warm.withValues(alpha: .25), tip.dx, tip.dy, 6);
    dot(warm, tip.dx, tip.dy, 2.7);
    for (final x in [54.0, 70.0, 89.0]) {
      final y = 137 - (x - 54) * .35;
      line(ink, x, y, x, y - 8, 2);
      line(sun, x, y - 8, x, y - 6, 2);
    }
  }

  void bike() {
    c.save();
    c.translate(262, 123);
    c.scale(.82);
    c.drawOval(
      const Rect.fromLTWH(-58, 9, 119, 10),
      Paint()..color = accent(0xff05151b, .05).withAlpha(153),
    );
    final chrome = Color.lerp(snow, summit, .42)!;
    for (final x in [-35.0, 32.0]) {
      dot(ink, x, 0, 16);
      dot(chrome, x, 0, 11.3);
      dot(accent(0xff173343, .17), x, 0, 10.2);
      for (var i = 0; i < 5; i++) {
        final dx = math.cos(i * math.pi / 5) * 10,
            dy = math.sin(i * math.pi / 5) * 10;
        line(chrome, x - dx, dy, x + dx, -dy, .6);
      }
      dot(chrome, x, 0, 3.8);
      dot(ink, x, 0, 2);
    }
    line(ink, -35, 0, -22, -39, 4.5);
    line(chrome, -36, -3, -24, -34, 1.7);
    line(ink, -22, -39, -12, -39, 3);
    line(ink, -20, -39, -22, -47, 1.3);
    line(ink, -26, -47, -21, -47, 3);
    line(ink, 32, 0, -8, 2, 6);
    line(chrome, 32, 0, 6, 2, 1.75);
    line(ink, 33, -23, 14, 0, 5);
    line(chrome, 27, -19, 16, -7, 1.4);
    shape(ink, [
      -26,
      -30,
      -16,
      -35,
      5,
      -30,
      10,
      -26,
      44,
      -30,
      49,
      -25,
      19,
      -16,
      10,
      5,
      -12,
      4,
    ]);
    shape(trailColor, [
      -24,
      -30,
      -15,
      -33,
      -2,
      -30,
      3,
      -24,
      -14,
      -21,
      -24,
      -25,
    ]);
    line(ink, -16, -19, -10, -3, 4);
    line(ink, -8, -17, -6, -2, 5);
    dot(chrome, -1, -5, 7);
    dot(ink, -1, -5, 5);
    for (var i = 0; i < 3; i++) {
      line(chrome, -14, -18 + i * 3, -4, -18 + i * 3, 1.3);
    }
    line(chrome, 3, 1, 39, -10, 5);
    line(ink, 12, -2, 41, -11, 3);
    line(action(0xffb56540, .52), 8, -26, 35, -29, 3.2);
    line(warm, 43, -27, 46, -27, 2);
    shape(ink, [24, -31, 25, -40, 42, -40, 43, -31]);
    line(chrome, 28, -39, 28, -33, 1.3);
    line(chrome, 38, -39, 38, -33, 1.3);
    dot(ink, -29, -29, 6.4);
    dot(sun, -31, -29, 4);
    if (night || gold || gray) {
      shape(sun.withValues(alpha: .18), [
        -32,
        -32,
        -86,
        -27,
        -98,
        -10,
        -32,
        -25,
      ]);
      dot(warm.withValues(alpha: .32 + .06 * math.sin(t * 8)), -31, -29, 9);
    }
    c.restore();
  }
}
