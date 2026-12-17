import 'package:material_ui/material_ui.dart';

class HollyBrand extends StatelessWidget {
  const HollyBrand({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'HollyBike',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: scheme.secondary,
                borderRadius: BorderRadius.circular(15),
              ),
              child: CustomPaint(painter: _Summit(scheme.onSecondary)),
            ),
            const SizedBox(width: 12),
            Text.rich(
              TextSpan(
                text: 'Holly',
                children: [
                  TextSpan(
                    text: 'Bike',
                    style: TextStyle(color: scheme.secondary),
                  ),
                ],
              ),
              style: TextStyle(
                color: scheme.onPrimary,
                fontSize: 30,
                letterSpacing: -1.6,
                fontVariations: const [FontVariation.weight(850)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Summit extends CustomPainter {
  const _Summit(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      const Offset(34, 13),
      4,
      Paint()..color = const Color(0xffffbd67),
    );
    final road = Path()
      ..moveTo(6, 32)
      ..lineTo(19, 12)
      ..lineTo(27, 25)
      ..lineTo(31, 20)
      ..lineTo(42, 35)
      ..lineTo(29, 35)
      ..lineTo(19, 20)
      ..lineTo(11, 32)
      ..close();
    canvas.drawPath(road, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_Summit oldDelegate) => ink != oldDelegate.ink;
}

class RideBackdrop extends StatelessWidget {
  const RideBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                Color.alphaBlend(
                  scheme.secondary.withValues(alpha: .12),
                  scheme.primary,
                ),
                scheme.primary,
                Color.alphaBlend(
                  scheme.tertiary.withValues(alpha: .06),
                  scheme.primary,
                ),
              ],
            ),
          ),
          child: CustomPaint(
            painter: _Contours(scheme.secondary.withValues(alpha: .13)),
          ),
        ),
      ),
    );
  }
}

class _Contours extends CustomPainter {
  const _Contours(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width.clamp(0, 920) / 600;
    if (scale == 0) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width - 600 * scale, 0);
    canvas.scale(scale);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    final path = Path()
      ..moveTo(-40, 270)
      ..cubicTo(110, 290, 24, 98, 214, 136)
      ..cubicTo(404, 174, 342, 381, 506, 268)
      ..cubicTo(670, 155, 532, 42, 690, 76);
    for (var i = 0; i < 19; i++) {
      canvas.drawPath(path, paint);
      canvas.translate(13, -9);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Contours oldDelegate) => color != oldDelegate.color;
}

class AuthPanel extends StatelessWidget {
  final Widget child;
  const AuthPanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(maxWidth: 448),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: scheme.primaryContainer.withValues(alpha: .92),
        border: Border.all(color: scheme.onPrimary.withValues(alpha: .13)),
        boxShadow: [
          BoxShadow(
            color: scheme.surface.withValues(alpha: .28),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}
