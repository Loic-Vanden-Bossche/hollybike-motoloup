import 'dart:ui';

import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';

class GlassSectionHeaderDelegate extends SliverPersistentHeaderDelegate {
  final String title;
  final bool animateTitle;
  final ColorScheme colorScheme;
  final String? badgeText;
  final Widget? trailing;
  final bool trailingWhenPinned;
  final double height;
  final double baseHorizontalMargin;

  const GlassSectionHeaderDelegate({
    required this.title,
    this.animateTitle = false,
    required this.colorScheme,
    this.badgeText,
    this.trailing,
    this.trailingWhenPinned = false,
    this.height = 52,
    this.baseHorizontalMargin = 0,
  });

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final target = (shrinkOffset > 0 || overlapsContent) ? 1.0 : 0.0;
    final club = ClubScope.customOf(context);

    return SizedBox.expand(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: target),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) {
          final horizontalMargin = baseHorizontalMargin + lerpDouble(0, 16, t)!;
          final verticalMargin = lerpDouble(0, 4, t)!;
          final radius = lerpDouble(0, club?.radius ?? 50, t)!;
          final blur = lerpDouble(0, 20, t)!;

          final textTheme = Theme.of(context).textTheme;
          final label = Text(
            title,
            key: ValueKey(title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                (club?.roadbook == true
                        ? textTheme.titleMedium
                        : textTheme.titleSmall)
                    ?.copyWith(
                      letterSpacing: 0.3,
                      color: colorScheme.onPrimary.withValues(
                        alpha: lerpDouble(0.65, 0.75, t)!,
                      ),
                    ),
          );
          return Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalMargin,
              vertical: verticalMargin,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: BackdropFilter(
                enabled: club == null,
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: RideSpacing.inset,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    color: club == null
                        ? colorScheme.primary.withValues(alpha: 0.6 * t)
                        : colorScheme.primary,
                    border: Border.all(
                      color: colorScheme.onPrimary.withValues(alpha: 0.1 * t),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 3,
                        height: 14,
                        margin: const EdgeInsets.only(right: RideSpacing.small),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(2),
                          color: colorScheme.secondary,
                        ),
                      ),
                      Expanded(
                        flex: MediaQuery.textScalerOf(context).scale(14) > 20
                            ? 3
                            : 1,
                        child:
                            animateTitle &&
                                !MediaQuery.disableAnimationsOf(context)
                            ? AnimatedSwitcher(
                                duration: const Duration(milliseconds: 190),
                                switchInCurve: const Interval(
                                  .35,
                                  1,
                                  curve: Curves.easeOutCubic,
                                ),
                                switchOutCurve: const Interval(
                                  .65,
                                  1,
                                  curve: Curves.easeIn,
                                ),
                                layoutBuilder: (current, previous) => Stack(
                                  alignment: Alignment.centerLeft,
                                  children: [...previous, ?current],
                                ),
                                child: label,
                              )
                            : label,
                      ),
                      if (trailing != null)
                        Flexible(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: trailingWhenPinned
                                ? Opacity(opacity: t, child: trailing)
                                : trailing,
                          ),
                        ),
                      if (badgeText != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              club?.radius ?? 50,
                            ),
                            color: colorScheme.secondary.withValues(
                              alpha: 0.14,
                            ),
                            border: Border.all(
                              color: colorScheme.secondary.withValues(
                                alpha: 0.28,
                              ),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            badgeText!,
                            style: TextStyle(
                              color: colorScheme.secondary,
                              fontSize: 11,
                              fontVariations: const [FontVariation.weight(700)],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  double get maxExtent => height;

  @override
  double get minExtent => height;

  @override
  bool shouldRebuild(covariant GlassSectionHeaderDelegate oldDelegate) {
    return oldDelegate.title != title ||
        oldDelegate.animateTitle != animateTitle ||
        oldDelegate.badgeText != badgeText ||
        oldDelegate.trailing != trailing ||
        oldDelegate.trailingWhenPinned != trailingWhenPinned ||
        oldDelegate.colorScheme != colorScheme ||
        oldDelegate.height != height ||
        oldDelegate.baseHorizontalMargin != baseHorizontalMargin;
  }
}

class PinnedSpacerHeaderDelegate extends SliverPersistentHeaderDelegate {
  final double height;

  const PinnedSpacerHeaderDelegate({required this.height});

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => SizedBox(height: height, width: double.infinity);

  @override
  double get maxExtent => height;

  @override
  double get minExtent => height;

  @override
  bool shouldRebuild(covariant PinnedSpacerHeaderDelegate oldDelegate) {
    return oldDelegate.height != height;
  }
}
