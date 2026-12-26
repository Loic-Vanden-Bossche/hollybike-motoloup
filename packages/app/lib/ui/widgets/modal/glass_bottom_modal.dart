import 'dart:ui';

import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/glass_backdrop.dart';
import 'package:material_ui/material_ui.dart';

class GlassBottomModal extends StatelessWidget {
  final Widget child;
  final double maxContentHeight;
  final EdgeInsets margin;
  final EdgeInsets contentPadding;
  final bool showGrabber;
  final bool blur;

  const GlassBottomModal({
    super.key,
    required this.child,
    this.maxContentHeight = double.infinity,
    this.margin = const EdgeInsets.fromLTRB(
      RideSpacing.gap,
      0,
      RideSpacing.gap,
      0,
    ),
    this.contentPadding = const EdgeInsets.symmetric(
      horizontal: RideSpacing.inset,
      vertical: RideSpacing.gap,
    ),
    this.showGrabber = true,
    this.blur = true,
  });

  static const _kTopRadius = 32.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: margin,
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(_kTopRadius),
          topRight: Radius.circular(_kTopRadius),
        ),
        child: Stack(
          children: [
            if (blur) ...[
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        scheme.primaryContainer.withValues(alpha: .97),
                        scheme.primaryContainer.withValues(alpha: .94),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: -70,
                left: -50,
                child: IgnorePointer(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                    child: Container(
                      width: 170,
                      height: 170,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.secondary.withValues(alpha: 0.09),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -60,
                right: -30,
                child: IgnorePointer(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
                    child: Container(
                      width: 180,
                      height: 180,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.tertiary.withValues(alpha: 0.10),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            GlassBackdrop(
              sigma: blur ? 22 : null,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(_kTopRadius),
                    topRight: Radius.circular(_kTopRadius),
                  ),
                  border: Border(
                    top: BorderSide(
                      color: scheme.onPrimary.withValues(alpha: 0.10),
                      width: 1,
                    ),
                    left: BorderSide(
                      color: scheme.onPrimary.withValues(alpha: 0.10),
                      width: 1,
                    ),
                    right: BorderSide(
                      color: scheme.onPrimary.withValues(alpha: 0.10),
                      width: 1,
                    ),
                  ),
                  color: blur
                      ? scheme.primaryContainer.withValues(alpha: .5)
                      : null,
                ),
                child: Padding(
                  padding: contentPadding,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showGrabber) ...[
                          _buildGrabber(scheme),
                          const SizedBox(height: RideSpacing.gap),
                        ],
                        // Allow scrollable content to shrink above the keyboard.
                        Flexible(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: maxContentHeight,
                            ),
                            child: child,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrabber(ColorScheme scheme) {
    return Container(
      width: 44,
      height: 4,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: scheme.onPrimary.withValues(alpha: 0.35),
      ),
    );
  }
}
