import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

/// Keep scrolling lists independent of the surface above them. The opaque
/// tint needs no readback when the content behind the bar changes.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.sigma, required this.child});

  final double? sigma;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (sigma case final blur?) {
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: child,
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final base = scheme.primaryContainer;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(scheme.secondary.withValues(alpha: .05), base),
            base,
            Color.alphaBlend(scheme.tertiary.withValues(alpha: .035), base),
          ],
        ),
      ),
      child: child,
    );
  }
}
