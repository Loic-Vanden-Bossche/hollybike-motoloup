import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/theme/club_palette.dart';
import 'package:material_ui/material_ui.dart';

/// Draw in a common coordinate space so a stadium and a full-width action
/// share the same finish. The label is laid out and painted by Material.
class ClubButtonPainter extends CustomPainter {
  ClubButtonPainter({
    required this.shape,
    required this.effect,
    required this.intensity,
    required this.action,
    required this.clubForeground,
    required this.dark,
    required this.pressed,
    required this.progress,
    required this.origin,
  }) : super(repaint: progress);

  final ShapeBorder shape;
  final ClubEffect effect;
  final double intensity;
  final Color action;
  final Color? clubForeground;
  final bool dark;
  final bool pressed;
  final Animation<double> progress;
  final double Function() origin;

  static const _frame = Rect.fromLTWH(0, 0, 336, 56);

  // Compute once per painter, never once per animation frame.
  late final ColorFilter? _tint = _finishFilter();

  ColorFilter? _finishFilter() {
    final chrome = effect == ClubEffect.chrome;
    final foreground = clubForeground;
    if (foreground == null && !chrome) return null;
    final shadow = Color.lerp(
      action,
      Colors.black,
      chrome ? .76 : (dark ? .48 : .60),
    )!;
    final light = Color.lerp(
      action,
      Colors.white,
      chrome ? .36 : (dark ? .40 : .32),
    )!;
    if (foreground == null) return clubDuotone(shadow, light);
    return dark
        ? clubDuotone(_readableEdge(shadow, foreground), light)
        : clubDuotone(shadow, _readableEdge(light, foreground));
  }

  // Long labels can extend beyond the central veil. Limit only the
  // unfavourable endpoint, keeping highlights at night and shadows by day.
  // Match finishMatrix in assets/ride_map/club_palette.js.
  Color _readableEdge(Color edge, Color foreground) {
    final ink = foreground.computeLuminance() + .05;
    bool readable(Color color) {
      final fill = color.computeLuminance() + .05;
      return (dark ? fill / ink : ink / fill) >= 4.65;
    }

    if (readable(edge)) return edge;
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 8; i++) {
      final t = (low + high) / 2;
      if (readable(Color.lerp(edge, action, t)!)) {
        high = t;
      } else {
        low = t;
      }
    }
    return Color.lerp(edge, action, high)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || intensity <= 0 || effect == ClubEffect.none) return;
    canvas.save();
    canvas.clipPath(shape.getOuterPath(Offset.zero & size));
    canvas.scale(size.width / _frame.width, size.height / _frame.height);
    final t = progress.value == 1 ? 0.0 : progress.value;
    // The effect supplies a texture, never an independent club palette.
    final tint = _tint;
    if (tint != null) canvas.saveLayer(_frame, Paint()..colorFilter = tint);
    final surface = _Surface(canvas, dark, t);
    switch (effect) {
      case ClubEffect.chrome:
        surface.chrome(origin());
      case ClubEffect.virage:
        surface.virage();
      case ClubEffect.grenat:
        surface.grenat(origin());
      case ClubEffect.glacier:
        surface.glacier();
      case ClubEffect.dune:
        surface.dune();
      case ClubEffect.lilas:
        surface.lilas();
      case ClubEffect.foret:
        surface.foret();
      case ClubEffect.rallye:
        surface.rallye();
      case ClubEffect.none:
        break;
    }

    // Keep details at the edges. On compact buttons and large lettering
    // protect the whole surface, not just a fixed central text rectangle.
    if (tint != null) canvas.restore();
    final base = action;
    final strength = intensity;
    if (strength < 1) {
      canvas.drawRect(
        _frame,
        Paint()..color = base.withValues(alpha: 1 - strength),
      );
    }
    {
      final margin = ((size.width - 174) / (2 * size.width)).clamp(0.0, .24);
      final edge = base.withValues(alpha: 0);
      final veil = base.withValues(
        alpha: tint != null ? (dark ? .52 : .78) : (dark ? .74 : .92),
      );
      canvas.drawRect(
        _frame,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            _frame.topRight,
            [edge, veil, veil, edge],
            [0, margin, 1 - margin, 1],
          ),
      );
    }
    if (pressed) {
      canvas.drawRect(
        _frame,
        Paint()
          ..color = dark ? const Color(0x20ffffff) : const Color(0x20000000),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ClubButtonPainter old) =>
      effect != old.effect ||
      intensity != old.intensity ||
      dark != old.dark ||
      action != old.action ||
      clubForeground != old.clubForeground ||
      shape != old.shape ||
      pressed != old.pressed ||
      progress != old.progress;
}

class _Surface {
  _Surface(this.canvas, this.dark, double t)
    : wave = math.sin(2 * math.pi * t),
      pulse = math.sin(math.pi * t),
      travel = (1 - math.cos(math.pi * t)) / 2;

  final Canvas canvas;
  final bool dark;
  final double wave, pulse, travel;
  static const _frame = ClubButtonPainter._frame;

  void _fill(
    List<Color> colors, {
    Offset start = Offset.zero,
    Offset end = const Offset(336, 56),
    List<double>? stops,
  }) {
    canvas.drawRect(
      _frame,
      Paint()
        ..shader = ui.Gradient.linear(
          start,
          end,
          colors,
          stops ?? List.generate(colors.length, (i) => i / (colors.length - 1)),
        ),
    );
  }

  void _glow(Offset at, double radius, Color color) {
    canvas.drawCircle(
      at,
      radius,
      Paint()
        ..shader = ui.Gradient.radial(at, radius, [
          color,
          color.withValues(alpha: 0),
        ]),
    );
  }

  void chrome(double origin) {
    final dx = -35 * wave + (origin - .5) * 44 * pulse;
    _fill(
      const [
        Color(0xff91a0b0),
        Color(0xffebf3fb),
        Colors.white,
        Color(0xffc6d2e0),
        Color(0xffe5eaf3),
        Color(0xfffbfcff),
        Color(0xffbfcbda),
        Color(0xff98a7bc),
        Color(0xffd7e1ee),
        Colors.white,
        Color(0xffb3bfce),
      ],
      start: Offset(dx, -5),
      end: Offset(326 + dx, 105),
      stops: const [0, .11, .21, .32, .46, .56, .68, .755, .83, .93, 1],
    );
    final grain = Paint()
      ..color = const Color(0x22ffffff)
      ..strokeWidth = .55;
    for (double y = 0; y < 56; y += 1.65) {
      canvas.drawLine(Offset(0, y), Offset(336, y), grain);
    }
    final x = 464 * travel - 64;
    _fill(
      const [
        Color(0x00ffffff),
        Color(0x38ffffff),
        Color(0xeeffffff),
        Color(0x25ffffff),
        Color(0x00ffffff),
      ],
      start: Offset(x - 86, 0),
      end: Offset(x + 68, 57),
    );
  }

  static final _road = Path()
    ..moveTo(-25, 46)
    ..cubicTo(12, 66, 8, 11, 42, 13)
    ..cubicTo(76, 15, 71, 62, 104, 48)
    ..cubicTo(137, 34, 132, 0, 167, 8)
    ..cubicTo(202, 16, 182, 59, 227, 48)
    ..cubicTo(272, 37, 250, 8, 280, 10)
    ..cubicTo(310, 12, 303, 57, 361, 22);
  static final _metric = _road.computeMetrics().single;

  void virage() {
    _fill(
      dark
          ? const [Color(0xffffc784), Color(0xffff9557), Color(0xffffbd71)]
          : const [Color(0xff843411), Color(0xffaa3d12), Color(0xff7f3010)],
    );
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = dark ? const Color(0x45772b1c) : const Color(0x62ffd9ba);
    for (var k = -3; k <= 3; k++) {
      canvas.save();
      canvas.translate(4.0 * k, -5.0 * k);
      canvas.drawPath(_road, pen);
      canvas.restore();
    }
    void marker(Offset at) {
      canvas.drawCircle(at, 4.7, Paint()..color = const Color(0xff16332f));
      canvas.drawCircle(at, 2.8, Paint()..color = const Color(0xff7bf8db));
    }

    marker(const Offset(42, 13));
    marker(const Offset(280, 10));
    if (pulse > 0) {
      final distance = _metric.length * travel;
      canvas.drawPath(
        _metric.extractPath(distance - 64, distance),
        pen
          ..strokeWidth = 2.6
          ..color = dark ? const Color(0xff8c3012) : const Color(0xfffff8dd),
      );
      marker(_metric.getTangentForOffset(distance)!.position);
    }
  }

  void grenat(double origin) {
    _fill(
      dark
          ? const [
              Color(0xffb77674),
              Color(0xffedb398),
              Color(0xffd88785),
              Color(0xfff3c1a6),
            ]
          : const [
              Color(0xff481726),
              Color(0xff95344d),
              Color(0xff702238),
              Color(0xffb1604e),
            ],
      end: const Offset(70, 97),
    );
    _glow(
      Offset(38 + wave * 16, 2),
      65,
      dark ? const Color(0xccffe0b4) : const Color(0xcce78259),
    );
    void ripple(double x, double y, double radius, double alpha) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(1, .73);
      canvas.rotate(-.43);
      final oval = Rect.fromCenter(
        center: Offset.zero,
        width: radius * 2,
        height: radius * 1.58,
      );
      final pen = Paint()..style = PaintingStyle.stroke;
      for (final (width, strength) in const [
        (10.0, .07),
        (4.0, .14),
        (.9, .8),
      ]) {
        canvas.drawOval(
          oval,
          pen
            ..strokeWidth = width
            ..color = const Color(0xfffff3c5)
                .withValues(alpha: strength * alpha),
        );
      }
      canvas.restore();
    }

    ripple(-13, 72, 98, 1);
    ripple(340, -42, 104, 1);
    if (pulse > 0) {
      ripple(336 * origin, 33, 237 * travel, pulse);
      ripple(336 * origin, 33, 164 * travel, pulse);
    }
  }

  // Stable geometry prevents flickering when unrelated widgets repaint.
  static final _noise = List.generate(
    256,
    (i) => (math.sin(i * 387.395 + 43.5) * 1344.562) % 1,
  );
  static double _rand(int i) => _noise[i % _noise.length];

  void glacier() {
    final colors = dark
        ? const [
            Color(0xff86f3e7),
            Color(0xff56cbdc),
            Color(0xffa0f1fc),
            Color(0xffb9f1fb),
            Color(0xff42b4cc),
            Color(0xff9dbffa),
            Color(0xffe2ffff),
          ]
        : const [
            Color(0xff124864),
            Color(0xff106966),
            Color(0xff165278),
            Color(0xff116779),
            Color(0xff3b8c87),
            Color(0xff245383),
            Color(0xff0e5969),
          ];
    _fill([colors[1], colors[3], colors[5]]);
    final points = List.generate(39, (k) {
      final i = k % 13, j = k ~/ 13;
      final shift = math.sin(i * .7 + 5 * travel) * pulse * 11;
      return Offset(
        i * 34 - 29 + _rand(k) * 25 + shift,
        (j - 1) * 49 + 15 + _rand(k + 44) * 25 + shift * .5,
      );
    });
    final pen = Paint();
    for (var k = 0; k < 26; k++) {
      if (k % 13 == 12) continue;
      final beam =
          (1 - (k % 13 - travel * 14 + 1).abs() * .84).clamp(0.0, 1.0) * pulse;
      for (final other in [k, k + 14]) {
        final color = colors[(_rand(other + 170) * colors.length).floor()];
        final facet = Path()
          ..addPolygon([points[k + 1], points[other], points[k + 13]], true);
        canvas.drawPath(
          facet,
          pen..color = Color.lerp(color, Colors.white, beam * .65)!,
        );
      }
    }
  }

  void dune() {
    final sand = dark
        ? const [
            Color(0xffffb562),
            Color(0xffff9656),
            Color(0xffed7243),
            Color(0xffd65434),
          ]
        : const [
            Color(0xffac552c),
            Color(0xff944125),
            Color(0xff83361e),
            Color(0xff743324),
          ];
    canvas.drawRect(
      _frame,
      Paint()..color = dark ? const Color(0xffffdaa0) : const Color(0xffd48446),
    );
    for (var j = 0; j < sand.length; j++) {
      final path = Path()..moveTo(-2, 58);
      for (double x = -2; x <= 340; x += 4) {
        path.lineTo(
          x,
          10 +
              j * 11 +
              math.sin(x / 41 + j * 1.33 + wave * .52) * 8 +
              math.cos(x / 27 - j + pulse) * 4,
        );
      }
      path
        ..lineTo(340, 59)
        ..close();
      canvas.drawPath(path, Paint()..color = sand[j]);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .85
          ..color = const Color(0x99ffe9b9),
      );
    }
    final dust = Paint()
      ..color = const Color(0x70ffdeaf)
      ..strokeWidth = .82;
    canvas.drawPoints(
      ui.PointMode.points,
      List.generate(
        230,
        (i) => Offset(
          (_rand(i) * 336 + 22 * _rand(i + 40) * wave) % 336,
          _rand(i + 77) * 56,
        ),
      ),
      dust,
    );
  }

  static final _star = Path()
    ..moveTo(0, -1)
    ..quadraticBezierTo(.1, -.1, 1, 0)
    ..quadraticBezierTo(.1, .1, 0, 1)
    ..quadraticBezierTo(-.1, .1, -1, 0)
    ..quadraticBezierTo(-.1, -.1, 0, -1);

  void lilas() {
    _fill(
      dark
          ? const [
              Color(0xff9aedff),
              Color(0xffb68af7),
              Color(0xffff91c0),
              Color(0xffa88afb),
            ]
          : const [
              Color(0xff5b43ae),
              Color(0xff843479),
              Color(0xff90265c),
              Color(0xff55379f),
            ],
    );
    _glow(
      Offset(102 + wave * 41, 7 + pulse * 24),
      96,
      dark ? const Color(0xddffd0d0) : const Color(0xddb95097),
    );
    _glow(
      Offset(269 - wave * 42, 64 - 50 * pulse),
      105,
      dark ? const Color(0xffa3efff) : const Color(0xff6246ce),
    );
    final ribbon = Path()
      ..moveTo(-2, 33)
      ..cubicTo(70, 105, 143, -54 + wave * 30, 221, 35)
      ..cubicTo(278, 70 - pulse * 68, 256, -33, 340, 24);
    final pen = Paint()..style = PaintingStyle.stroke;
    for (final (width, opacity) in const [
      (28.0, .07),
      (13.0, .14),
      (1.0, .7),
    ]) {
      canvas.drawPath(
        ribbon,
        pen
          ..strokeWidth = width
          ..color = Colors.white.withValues(alpha: opacity),
      );
    }
    for (final (x, y, s) in const [
      (36.0, 15.0, 1.0),
      (51.0, 26.0, .42),
      (285.0, 37.0, .9),
      (306.0, 16.0, .47),
    ]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(.2 + .8 * pulse);
      canvas.scale(s * (5 + 4 * pulse));
      canvas.drawPath(_star, Paint()..color = Colors.white);
      canvas.restore();
    }
  }

  static final _leaf = Path()
    ..moveTo(0, 0)
    ..quadraticBezierTo(4, -12, 29, -3)
    ..quadraticBezierTo(17, 11, 0, 0);
  static final _branch = Path()
    ..moveTo(0, 0)
    ..quadraticBezierTo(29, -2, 73, 12);
  void foret() {
    _fill(
      dark
          ? const [
              Color(0xff68b77a),
              Color(0xffcdde77),
              Color(0xffcedf71),
              Color(0xff65ba78),
            ]
          : const [
              Color(0xff1b4e36),
              Color(0xff4d692b),
              Color(0xff345e38),
              Color(0xff1c432a),
            ],
    );
    final shadow = Paint()
      ..color = dark ? const Color(0x77205936) : const Color(0x85102f26);
    final stem = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x66073e35);
    final vein = Paint()
      ..color = const Color(0x63d9ffc5)
      ..strokeWidth = .7;
    for (var side = 0; side < 2; side++) {
      canvas.save();
      if (side == 1) {
        canvas.translate(336, 56);
        canvas.rotate(math.pi);
      }
      for (var j = 0; j < 3; j++) {
        canvas.save();
        canvas.translate(-8.0 + j * 32, -3);
        canvas.rotate(.55 + j * .53 + math.sin(5 * travel + j) * pulse * .22);
        canvas.drawPath(_branch, stem);
        for (var i = 0; i < 5; i++) {
          final x = 9.0 + i * 13;
          canvas.save();
          canvas.translate(x, x * x * .0025);
          canvas.rotate(
            (i.isEven ? .81 : -.83) + i * .09 + (j + 1) * wave * .05,
          );
          canvas.scale(.67 + _rand(i + j * 6) * .54);
          canvas.drawPath(_leaf, shadow);
          canvas.drawLine(Offset.zero, const Offset(23, -3), vein);
          canvas.restore();
        }
        canvas.restore();
      }
      canvas.restore();
    }
    _glow(Offset(63 + 210 * pulse, 22), 44, const Color(0x61ffec92));
  }

  void rallye() {
    _fill(
      dark
          ? const [
              Color(0xffffb932),
              Color(0xffffbf44),
              Color(0xfff9a52a),
              Color(0xfff07365),
            ]
          : const [
              Color(0xff632938),
              Color(0xff895211),
              Color(0xff7d480c),
              Color(0xffa12841),
            ],
    );
    canvas.save();
    canvas.skew(-.38, 0);
    for (var i = -2; i < 10; i++) {
      final shade = Paint()
        ..color = const Color(0xff28202a)
            .withValues(alpha: ((8 - i) * .112).clamp(0, .8));
      for (var j = 0; j < 5; j++) {
        if ((i + j).isEven) {
          canvas.drawRect(
            Rect.fromLTWH(i * 12 + 24 * travel, j * 12.0, 12, 12),
            shade,
          );
        }
      }
    }
    for (final (dx, w, color) in const [
      (0, 5.0, 0xfffff1c8),
      (9, 15.0, 0xffd82e49),
      (28, 5.0, 0xff252029),
      (38, 18.0, 0xff252029),
    ]) {
      canvas.drawRect(
        Rect.fromLTWH(275 + dx + 26 * wave, 0, w, 56),
        Paint()..color = Color(color),
      );
    }
    canvas.restore();
  }
}
