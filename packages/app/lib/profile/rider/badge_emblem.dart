import 'dart:math' as math;

import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The surrounding badge or level provides its accessible name and progress.
class BadgeEmblem extends StatelessWidget {
  final IconData icon;
  final Color tone;
  final bool earned;
  final int tier;
  final double size;

  const BadgeEmblem({
    super.key,
    required this.icon,
    required this.tone,
    required this.earned,
    required this.tier,
    this.size = 72,
  }) : assert(tier >= 1 && tier <= 4);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.dark
        ? colors.onPrimary
        : colors.primaryContainer;
    final ink = !earned
        ? colors.onPrimaryContainer
        : colors.isClub
        ? light
        : const Color(0xfffffae9);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _Enamel(tone, ink, earned, colors, tier),
          child: Align(
            alignment: const Alignment(0, -.25),
            child: Icon(
              icon,
              size: size * .36,
              color: ink,
              applyTextScaling: false,
            ),
          ),
        ),
      ),
    );
  }
}

class _Enamel extends CustomPainter {
  final Color tone, ink;
  final bool earned;
  final ColorScheme colors;
  final int tier;
  const _Enamel(this.tone, this.ink, this.earned, this.colors, this.tier);

  // Shared contours in a 100 × 100 drawing space. All sizes use the same die.
  static final _die = Path()
    ..moveTo(48, 3)
    ..quadraticBezierTo(50, 2, 52, 3)
    ..lineTo(88, 24)
    ..quadraticBezierTo(90, 25, 90, 28)
    ..lineTo(90, 68)
    ..quadraticBezierTo(90, 71, 88, 72)
    ..lineTo(52, 93)
    ..quadraticBezierTo(50, 94, 48, 93)
    ..lineTo(12, 72)
    ..quadraticBezierTo(10, 71, 10, 68)
    ..lineTo(10, 28)
    ..quadraticBezierTo(10, 25, 12, 24)
    ..close();
  static final _star = Path()
    ..addPolygon([
      for (var i = 0; i < 10; i++)
        Offset.fromDirection((i / 5 - .5) * math.pi, i.isEven ? 4.9 : 2.45),
    ], true);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100);
    final paint = Paint();
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    final metal = earned ? tone : ink;
    final night = colors.brightness == Brightness.dark;
    final dark = night ? colors.surface : colors.onPrimary;
    final light = night ? colors.onPrimary : colors.primaryContainer;
    final edge = mix(
      metal,
      colors.isClub ? dark : const Color(0xff061d25),
      earned ? .68 : .34,
    );
    final shine = mix(
      metal,
      colors.isClub ? light : const Color(0xfffff8e6),
      earned ? .82 : .48,
    );
    // Keep the enamel dark enough for the symbol on bright club themes.
    final face = earned
        ? HSLColor.fromColor(tone).withLightness(.25).toColor()
        : colors.isClub
        ? colors.primaryContainer
        : night
        ? const Color(0xff243942)
        : const Color(0xffe6edee);
    const bounds = Rect.fromLTWH(10, 3, 80, 90);
    void stamp(double scale, double drop, Paint fill) {
      canvas.save();
      canvas.translate(50, 48 + drop);
      canvas.scale(scale);
      canvas.translate(-50, -48);
      canvas.drawPath(_die, fill);
      canvas.restore();
    }

    stamp(1, earned ? 4 : 2, paint..color = edge);
    stamp(
      1,
      0,
      paint
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [metal, shine, metal, edge, shine, metal],
          stops: const [0, .22, .42, .62, .78, 1],
        ).createShader(bounds),
    );
    stamp(
      .90,
      0,
      paint
        ..shader = null
        ..color = edge,
    );
    stamp(
      .86,
      0,
      paint
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            mix(face, shine, .19),
            face,
            mix(face, edge, earned ? .46 : .09),
          ],
        ).createShader(bounds),
    );

    const hub = Offset(50, 42);
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = edge.withValues(alpha: .55);
    canvas.drawCircle(hub.translate(0, .9), 23, paint);
    canvas.drawCircle(
      hub,
      23,
      paint..color = earned ? shine : ink.withValues(alpha: .5),
    );
    paint.style = PaintingStyle.fill;
    for (final x in [19.5, 80.5]) {
      canvas.drawCircle(Offset(x, 43), 2.6, paint..color = edge);
      canvas.drawCircle(Offset(x, 42), 2, paint..color = shine);
    }
    canvas.translate(50 - (tier - 1) * 5.2, 70.7);
    paint.color = earned ? ink : ink.withValues(alpha: .78);
    for (var i = 0; i < tier; i++) {
      canvas.drawPath(_star, paint);
      canvas.translate(10.4, 0);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Enamel old) =>
      tone != old.tone ||
      earned != old.earned ||
      ink != old.ink ||
      colors != old.colors ||
      tier != old.tier;
}
