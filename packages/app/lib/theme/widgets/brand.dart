import 'package:material_ui/material_ui.dart';
import 'package:hollybike/theme/club_finish.dart';

import 'club_header_painter.dart';
import 'holly_mark.dart';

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
            const HollyMark(),
            const SizedBox(width: 12),
            Text.rich(hollyWordmark(scheme)),
          ],
        ),
      ),
    );
  }
}

TextSpan hollyWordmark(ColorScheme scheme) => TextSpan(
  text: 'Holly',
  style: TextStyle(
    fontFamily: 'Inter',
    color: scheme.onPrimary,
    fontSize: 30,
    letterSpacing: -1.45,
    fontVariations: const [FontVariation.weight(810)],
  ),
  children: [
    TextSpan(
      text: 'Bike',
      style: TextStyle(color: scheme.secondary),
    ),
  ],
);

class RideBackdrop extends StatelessWidget {
  const RideBackdrop({super.key, this.progress});
  final Animation<double>? progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final finish = Theme.of(context).extension<ClubFinish>();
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
            painter: finish == null
                ? _Contours(scheme.secondary.withValues(alpha: .13))
                : ClubHeaderPainter(
                    finish,
                    scheme.secondary,
                    MediaQuery.disableAnimationsOf(context) ? null : progress,
                  ),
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
