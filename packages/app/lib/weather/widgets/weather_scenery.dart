import 'package:hollybike/theme/holly_theme.dart';

import 'dart:math' as math;

import 'package:hollybike/weather/types/weather_condition.dart';
import 'package:material_ui/material_ui.dart';

/// The left of the valley is kept quiet for the forecast text. All the
/// scenery is drawn in one static layer, including the precipitation.
class WeatherScenery extends StatelessWidget {
  const WeatherScenery({
    super.key,
    required this.condition,
    required this.isDay,
  });

  final WeatherCondition condition;
  final bool isDay;

  @override
  Widget build(BuildContext context) => ClubIllustration(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _Panorama(_Sky.of(condition), isDay),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

/// A small, static counterpart for the hourly strip.
class WeatherGlyph extends StatelessWidget {
  const WeatherGlyph({
    super.key,
    required this.condition,
    required this.isDay,
    this.size = 26,
  });

  final WeatherCondition condition;
  final bool isDay;
  final double size;

  @override
  Widget build(BuildContext context) => ClubIllustration(
    child: CustomPaint(
      size: Size.square(size),
      painter: _Glyph(_Sky.of(condition), isDay, Theme.of(context).brightness),
    ),
  );
}

enum _Sky {
  clear,
  scattered,
  overcast,
  fog,
  rain,
  snow,
  thunder;

  static _Sky of(WeatherCondition c) => switch (c) {
    WeatherCondition.clearSky => clear,
    WeatherCondition.mainlyClear || WeatherCondition.partlyCloudy => scattered,
    WeatherCondition.overcast => overcast,
    WeatherCondition.fog || WeatherCondition.depositingRimeFog => fog,
    WeatherCondition.snowFallSlight ||
    WeatherCondition.snowFallModerate ||
    WeatherCondition.snowFallHeavy ||
    WeatherCondition.snowGrains ||
    WeatherCondition.snowShowersSlight ||
    WeatherCondition.snowShowersHeavy => snow,
    WeatherCondition.thunderstormSlightOrModerate ||
    WeatherCondition.thunderstormWithHailSlight ||
    WeatherCondition.thunderstormWithHailHeavy => thunder,
    _ => rain,
  };

  bool get bright => this == clear || this == scattered;
  bool get wet => this == rain || this == thunder;
}

void _sunOrMoon(
  Canvas c,
  Offset position,
  double radius,
  bool day,
  Color color,
) {
  if (day) {
    c.drawCircle(position, radius, Paint()..color = color);
  } else {
    // A cutout keeps the sky or the current chip background visible.
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: position, radius: radius)),
      Path()..addOval(
        Rect.fromCircle(
          center: position + const Offset(.44, -.32) * radius,
          radius: radius * .9,
        ),
      ),
    );
    c.drawPath(moon, Paint()..color = color);
  }
}

class _Glyph extends CustomPainter {
  const _Glyph(this.sky, this.day, this.brightness);
  final _Sky sky;
  final bool day;
  final Brightness brightness;

  @override
  bool shouldRepaint(_Glyph old) =>
      sky != old.sky || day != old.day || brightness != old.brightness;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final dark = brightness == Brightness.dark;
    final light = dark ? const Color(0xffebfbff) : const Color(0xff527b90);
    final sun = dark ? const Color(0xffffc15f) : const Color(0xffed851b);
    final blue = dark ? const Color(0xff76dcff) : const Color(0xff0078a6);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    if (sky == _Sky.clear || sky == _Sky.scattered) {
      final full = sky == _Sky.clear;
      final center = full ? const Offset(16, 16) : const Offset(11, 12);
      if (day) {
        stroke.color = sun;
        for (var i = 0; i < 8; i++) {
          final ray = Offset.fromDirection(i * math.pi / 4);
          canvas.drawLine(
            center + ray * (full ? 10.5 : 8),
            center + ray * (full ? 13.5 : 10),
            stroke,
          );
        }
      } else {
        canvas.drawCircle(
          center + const Offset(5, -4),
          1.7,
          Paint()..color = light,
        );
      }
      _sunOrMoon(
        canvas,
        center,
        (full ? 7.0 : 5.2) + (day ? 0.0 : 4.0),
        day,
        day ? sun : light,
      );
    }
    if (sky != _Sky.clear) {
      final cloud = Path()
        ..moveTo(8, 18)
        ..cubicTo(0, 18, 0, 7, 8, 7)
        ..cubicTo(10, -2, 23, -2, 24, 8)
        ..cubicTo(32, 8, 32, 18, 25, 18)
        ..close();
      canvas.save();
      if (sky == _Sky.scattered) {
        canvas.translate(5, 12);
        canvas.scale(.89);
      } else {
        canvas.translate(0, sky == _Sky.overcast ? 6 : 1);
      }
      final box = cloud.getBounds();
      canvas.drawPath(
        cloud,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [light, const Color(0xff8daec6)]
                : [const Color(0xffcee6ed), const Color(0xff83aabe)],
          ).createShader(box),
      );
      if (!dark) {
        canvas.drawPath(
          cloud,
          stroke
            ..color = light
            ..strokeWidth = 1.5,
        );
      }
      canvas.restore();
      stroke.strokeWidth = 2.4;
      if (sky == _Sky.thunder) {
        canvas.drawPath(
          Path()
            ..moveTo(16, 15)
            ..lineTo(23, 15)
            ..lineTo(18, 21)
            ..lineTo(22, 21)
            ..lineTo(11, 32)
            ..lineTo(14, 24)
            ..lineTo(10, 24)
            ..close(),
          Paint()..color = sun,
        );
      } else if (sky == _Sky.fog) {
        canvas.drawLine(
          const Offset(3, 23),
          const Offset(24, 23),
          stroke..color = light,
        );
        canvas.drawLine(const Offset(8, 28), const Offset(28, 28), stroke);
      } else if (sky == _Sky.snow || sky == _Sky.rain) {
        for (final x in [9.0, 16.0, 23.0]) {
          final y = x == 16 ? 25.0 : 23.0;
          if (sky == _Sky.rain) {
            canvas.drawLine(
              Offset(x, y),
              Offset(x - 2, y + 4),
              stroke..color = blue,
            );
          } else {
            canvas.drawCircle(Offset(x, y + 1), 2.2, Paint()..color = blue);
          }
        }
      }
    }
    canvas.restore();
  }
}

class _Panorama extends CustomPainter {
  const _Panorama(this.sky, this.day);
  final _Sky sky;
  final bool day;

  @override
  bool shouldRepaint(_Panorama old) => sky != old.sky || day != old.day;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final x = size.width / 340, y = size.height / 155;
    canvas.scale(x, y);
    _Valley(canvas, sky, day, x / y).draw();
    canvas.restore();
  }
}

class _Valley {
  _Valley(this.c, this.sky, this.day, this.aspect);
  final Canvas c;
  final _Sky sky;
  final bool day;
  final double aspect;

  static const ink = Color(0xff071921);
  static const mint = Color(0xff5dffdb);
  static const orange = Color(0xffff8648);
  late final Color light = day
      ? const Color(0xfffff3c9)
      : const Color(0xffd5efff);
  late final Color ice = day
      ? const Color(0xffeffaff)
      : const Color(0xff9ec2df);
  late final Color top = switch (sky) {
    _Sky.thunder => const Color(0xff222039),
    _Sky.rain => const Color(0xff294f68),
    _Sky.overcast || _Sky.fog || _Sky.snow => const Color(0xff5a7c92),
    _ => const Color(0xff1477ac),
  };
  late final Color horizon = switch (sky) {
    _Sky.thunder => const Color(0xffb49ac7),
    _Sky.rain => const Color(0xffaff0e2),
    _Sky.overcast || _Sky.fog || _Sky.snow => const Color(0xffe6f4f3),
    _ => const Color(0xffffda9e),
  };
  late final peak = day ? const Color(0xff326378) : const Color(0xff183652);
  late final forest = day ? const Color(0xff155552) : const Color(0xff0c3544);

  final _paint = Paint();
  void fill(Path path, Color color) => c.drawPath(path, _paint..color = color);
  void line(
    double x,
    double y,
    double dx,
    double dy,
    Color color,
    double width,
  ) => c.drawLine(
    Offset(x, y),
    Offset(x + dx, y + dy),
    _paint
      ..color = color
      ..strokeWidth = width,
  );

  void fade(double y, double bottom, Color a, Color b) {
    final box = Rect.fromLTRB(0, y, 340, bottom);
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

  void draw() {
    final lightBand = day
        ? horizon
        : Color.lerp(horizon, const Color(0xff284069), .68)!;
    fade(0, 84, day ? top : const Color(0xff05142e), lightBand);
    _sky();
    _mountains(lightBand);
    _lake(lightBand);
    _road();
    _rider();
    _precipitation();
  }

  void _sky() {
    if (sky.bright) {
      if (!day) {
        for (var i = 0; i < 54; i++) {
          c.drawCircle(
            Offset(i * 83.8 % 340, i * i * 7.6 % 65),
            .4 + i % 4 * .2,
            _paint..color = const Color(0xbce0f7ff),
          );
        }
      }
      c.save();
      c.translate(264, 31);
      _fit();
      final halo = Rect.fromCircle(center: Offset.zero, radius: 48);
      c.drawOval(
        halo,
        Paint()
          ..shader = RadialGradient(
            colors: [
              light.withValues(alpha: day ? .75 : .38),
              light.withValues(alpha: 0),
            ],
          ).createShader(halo),
      );
      _sunOrMoon(c, Offset.zero, day ? 16 : 12, day, light);
      c.restore();
    }
    if (sky == _Sky.thunder) {
      fill(
        Path()
          ..moveTo(283, 8)
          ..lineTo(249, 36)
          ..lineTo(260, 34)
          ..lineTo(242, 63)
          ..lineTo(268, 29)
          ..lineTo(256, 31)
          ..close(),
        ice,
      );
    }
    if (sky != _Sky.clear) {
      final bright = sky == _Sky.scattered;
      final cloud = Path()
        ..moveTo(-74, 0)
        ..quadraticBezierTo(-53, -7, -39, -5)
        ..quadraticBezierTo(-24, -23, -9, -15)
        ..quadraticBezierTo(10, -36, 34, -9)
        ..quadraticBezierTo(51, -12, 72, 0)
        ..close();
      for (var i = 0; i < (bright ? 3 : 7); i++) {
        c.save();
        c.translate(176.0 + i * 69 % 188, 40.0 - i * 17 % 42);
        c.scale(1 + i * .08, bright ? .45 : 1);
        final front = sky.wet ? top : ice;
        final tint = front.withValues(alpha: day ? .65 : .26);
        fill(cloud, tint);
        line(-51, 4, 83, 0, tint, 1.3);
        c.restore();
      }
    }
  }

  // Compensate for tall cards at large accessibility font sizes.
  void _fit() => c.scale(math.min(1.0, 1 / aspect), math.min(1.0, aspect));

  void _mountains(Color glow) {
    fill(
      Path()
        ..moveTo(0, 36)
        ..lineTo(102, 62)
        ..lineTo(148, 29)
        ..lineTo(201, 60)
        ..lineTo(243, 45)
        ..lineTo(266, 62)
        ..lineTo(302, 37)
        ..lineTo(340, 62)
        ..lineTo(340, 89)
        ..lineTo(0, 89)
        ..close(),
      Color.lerp(glow, peak, .45)!,
    );
    void summit(double x, double y, double scale) {
      c.save();
      c.translate(x, y);
      c.scale(scale);
      fill(
        Path()
          ..moveTo(-76, 64)
          ..lineTo(-40, 35)
          ..lineTo(-34, 34)
          ..lineTo(0, 0)
          ..lineTo(13, 19)
          ..lineTo(20, 17)
          ..lineTo(37, 39)
          ..lineTo(67, 59)
          ..lineTo(67, 76)
          ..lineTo(-76, 76)
          ..close(),
        peak,
      );
      fill(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-34, 34)
          ..lineTo(-40, 35)
          ..lineTo(-71, 62)
          ..lineTo(-16, 34)
          ..lineTo(-24, 50)
          ..lineTo(-4, 28)
          ..close(),
        Color.lerp(peak, glow, .5)!,
      );
      fill(
        Path()
          ..moveTo(20, 17)
          ..lineTo(1, 47)
          ..lineTo(17, 33)
          ..lineTo(17, 28)
          ..close(),
        Color.lerp(peak, glow, .29)!,
      );
      fill(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-27, 27)
          ..lineTo(-8, 14)
          ..lineTo(-4, 17)
          ..lineTo(0, 9)
          ..lineTo(8, 22)
          ..lineTo(11, 20)
          ..lineTo(12, 26)
          ..lineTo(20, 17)
          ..lineTo(13, 19)
          ..close(),
        ice,
      );
      c.restore();
    }

    summit(215, 33, .92);
    summit(316, 26, 1.05);
    fade(
      50,
      84,
      glow.withValues(alpha: 0),
      glow.withValues(alpha: sky == _Sky.fog ? .96 : .34),
    );
  }

  void _lake(Color glow) {
    fade(83, 121, Color.lerp(glow, mint, .22)!, peak);
    for (var i = 0; i < 18; i++) {
      line(
        156 + i * 29 % 144.0,
        84 + i * 3.13 % 15,
        5 + i % 13.0,
        0,
        light.withValues(alpha: .48),
        .8,
      );
    }
    fill(
      Path()
        ..moveTo(0, 29)
        ..lineTo(168, 60)
        ..lineTo(232, 85)
        ..lineTo(162, 89)
        ..lineTo(0, 150)
        ..close(),
      forest,
    );
    fill(
      Path()
        ..moveTo(340, 50)
        ..lineTo(268, 85)
        ..lineTo(340, 91)
        ..close(),
      forest,
    );
    final pines = Path();
    for (var i = 0; i < 27; i++) {
      final x = 172 + i * 6.7;
      if (x > 232 && x < 272) continue;
      final y = x < 232 ? 87 - (232 - x) * .38 : 86 - (x - 272) * .46;
      final h = 5 + i * 19 % 9.0;
      pines.moveTo(x, y - h);
      pines.lineTo(x + h * .2, y);
      pines.lineTo(x - h * .2, y);
      pines.close();
    }
    fill(pines, forest);
    if (sky == _Sky.fog) {
      fade(39, 93, glow.withValues(alpha: 0), glow.withValues(alpha: .78));
      for (var i = 0; i < 5; i++) {
        line(
          154 + i * 81 % 129.0,
          57 + 8.0 * i,
          102,
          0,
          glow.withValues(alpha: .6),
          3,
        );
      }
    }
  }

  void _road() {
    final verge = Color.lerp(ink, forest, .45)!;
    fill(
      Path()
        ..moveTo(0, 79)
        ..lineTo(153, 89)
        ..lineTo(229, 108)
        ..lineTo(305, 96)
        ..lineTo(340, 68)
        ..lineTo(340, 155)
        ..lineTo(0, 155)
        ..close(),
      sky == _Sky.snow ? ice : verge,
    );
    for (final x in [198.0, 174.0, 315.0, 326.0, 338.0]) {
      final h = x < 200 ? 27.0 : (x - 300) * 1.65;
      final y = x < 200 ? 110.0 : 98.0;
      line(x, y, 0, -h * .72, ink, 2);
      final tree = Path();
      for (var i = 0; i < 3; i++) {
        final w = h * (.12 + i * .04);
        final top = y - h * (1 - i * .2);
        tree.moveTo(x, top);
        tree.lineTo(x - w, top + h * .44);
        tree.lineTo(x, top + h * .38);
        tree.lineTo(x + w, top + h * .44);
        tree.close();
      }
      fill(tree, ink);
    }
    final road = Path()
      ..moveTo(108, 157)
      ..cubicTo(138, 116, 288, 117, 283, 105)
      ..quadraticBezierTo(281, 100, 242, 99)
      ..quadraticBezierTo(316, 98, 318, 113)
      ..quadraticBezierTo(318, 121, 298, 157)
      ..close();
    fill(road, Color.lerp(peak, ink, .5)!);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = ice.withValues(alpha: .67);
    c.drawPath(road, paint);
    for (final dash in [
      Path()
        ..moveTo(186, 158)
        ..quadraticBezierTo(197, 144, 222, 137),
      Path()
        ..moveTo(237, 132)
        ..lineTo(261, 125),
      Path()
        ..moveTo(271, 122)
        ..lineTo(283, 118),
      Path()
        ..moveTo(290, 115)
        ..lineTo(297, 112),
    ]) {
      c.drawPath(dash, paint..strokeWidth = 2);
    }
    for (final x in [308.0, 320.0, 330.0]) {
      final y = 164 - (x - 300) * 1.85;
      line(x, y, 0, -11, ink, 3.4);
      line(x, y - 10, 0, -5, ice, 3.4);
      line(x, y - 12, 0, -2, orange, 3.4);
    }
  }

  void _rider() {
    c.save();
    c.translate(275, 142);
    _fit();
    c.drawOval(
      const Rect.fromLTWH(-26, -4, 49, 7),
      _paint..color = const Color(0x95020b15),
    );
    c.rotate(-.16);
    final chrome = Color.lerp(ice, peak, .36)!;
    void stroke(
      double x,
      double y,
      double dx,
      double dy,
      Color color,
      double width,
    ) {
      _paint.strokeCap = StrokeCap.round;
      line(x, y, dx, dy, color, width);
    }

    // Tyres, swing arm, exhaust and mirrors.
    stroke(11, -18, 0, 7, ink, 7);
    stroke(-3, -13, 0, 9, ink, 10);
    stroke(-1, -12, 0, 8, chrome, 1.4);
    stroke(-4, -5, 12, -9, ink, 3);
    stroke(5, -8, 4, -5, chrome, 4);
    stroke(5, -8, 4, -5, ink, 1.8);
    for (final side in [-1.0, 1.0]) {
      stroke(6 + side * 11, -25, side * 3, -6, ink, 1.4);
      stroke(6 + side * 14, -31, side * 2, -.5, ink, 3);
    }
    fill(
      Path()
        ..moveTo(-13, -17)
        ..lineTo(-11, -24)
        ..lineTo(15, -28)
        ..lineTo(18, -17)
        ..lineTo(4, -10)
        ..lineTo(-9, -11)
        ..close(),
      ink,
    );
    // Jacket with a reflective chevron.
    stroke(10, -31, 8, 7, ink, 5);
    stroke(-5, -31, -5, 8, ink, 5);
    fill(
      Path()
        ..moveTo(-7, -32)
        ..quadraticBezierTo(2, -40, 13, -33)
        ..lineTo(8, -20)
        ..lineTo(-6, -20)
        ..close(),
      ink,
    );
    stroke(-5, -32, 7, 4, mint, 2.3);
    stroke(2, -28, 9, -5, mint, 2.3);
    stroke(-5, -23, 13, -.8, chrome, 1.6);
    // Helmet and smoked visor.
    c.drawCircle(const Offset(4, -41), 6.7, _paint..color = ink);
    c.drawCircle(const Offset(4, -41), 5.7, _paint..color = ice);
    stroke(8, -42, 2, 0, ink, 3.5);
    stroke(0, -40, 6, 2, forest, 2);
    stroke(-10, -19, 16, -1, chrome, 1.2);
    stroke(-9, -16, 12, -1, orange, 3);
    stroke(-7, -16, 8, -.7, light, 1.1);
    c.restore();
  }

  void _precipitation() {
    if (!sky.wet && sky != _Sky.snow) return;
    _paint.strokeCap = StrokeCap.round;
    for (var i = 0; i < 79; i++) {
      final x = (i * 43.8 + i * i * .71) % 345;
      final y = (i * 87.6 + i * i * .39) % 155;
      if (sky.wet) {
        line(x, y, -2.7, 7.5, ice.withValues(alpha: .5), .7);
      } else {
        c.drawCircle(Offset(x, y), .7 + i % 3 * .45, _paint..color = ice);
      }
    }
  }
}
