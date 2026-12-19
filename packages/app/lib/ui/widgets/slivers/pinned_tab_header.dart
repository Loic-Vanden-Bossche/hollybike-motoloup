import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

/// Pins tabs below the system/app bar as the preceding banner scrolls away.
class PinnedTabHeader extends StatelessWidget {
  final double topInset;
  final Widget child;
  final bool hidden;
  final bool shieldContent;

  const PinnedTabHeader({
    super.key,
    required this.topInset,
    required this.child,
    this.hidden = false,
    this.shieldContent = false,
  });

  @override
  Widget build(BuildContext context) {
    final handle = NestedScrollView.sliverOverlapAbsorberHandleFor(context);
    final base = Theme.of(context).colorScheme.primary;
    final tabs = TweenAnimationBuilder<double>(
      tween: Tween(end: hidden ? 0 : 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      curve: Curves.easeInOutCubic,
      builder: (context, visibility, child) => ClipRect(
        child: Align(
          heightFactor: visibility,
          child: Opacity(opacity: visibility, child: child),
        ),
      ),
      child: IgnorePointer(
        ignoring: hidden,
        child: Padding(
          padding: const EdgeInsets.only(bottom: RideSpacing.small),
          child: SizedBox(height: 52, child: child),
        ),
      ),
    );
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final bannerRemaining =
            constraints.viewportMainAxisExtent -
            constraints.remainingPaintExtent;
        // Include the gap in the absorbed extent so each tab's scroll view
        // reserves exactly the space occupied by the floating controls.
        final gap = (topInset - bannerRemaining).clamp(0.0, topInset);
        return SliverOverlapAbsorber(
          handle: handle,
          sliver: PinnedHeaderSliver(
            child: Stack(
              children: [
                // Soften the seam where the top blur ends and the tabs begin.
                // Keep the glass controls themselves sharp.
                if (gap > 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              base.withValues(alpha: 0),
                              base.withValues(
                                alpha:
                                    (shieldContent ? .98 : .85) *
                                    gap /
                                    topInset,
                              ),
                              if (shieldContent)
                                base.withValues(alpha: .98 * gap / topInset),
                              base.withValues(alpha: 0),
                            ],
                            stops: shieldContent
                                ? const [0, .52, .9, 1]
                                : const [0, .62, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    RideSpacing.inset,
                    gap + RideSpacing.small,
                    RideSpacing.inset,
                    0,
                  ),
                  child: tabs,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
