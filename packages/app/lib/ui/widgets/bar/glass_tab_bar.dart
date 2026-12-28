/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/glass_backdrop.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';

class GlassTabItem {
  final IconData icon;
  final String label;
  final String? shortLabel;

  const GlassTabItem({
    required this.icon,
    required this.label,
    this.shortLabel,
  });
}

class GlassTabBar extends StatelessWidget {
  final TabController? controller;
  final List<GlassTabItem> items;
  final int? compactIndex;
  final bool showCompactLabels;
  final bool keepLabelsVisible;
  final bool blur;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry tabBarPadding;

  const GlassTabBar({
    super.key,
    this.controller,
    this.compactIndex,
    this.showCompactLabels = false,
    this.keepLabelsVisible = false,
    this.blur = true,
    required this.items,
    this.margin = const EdgeInsets.symmetric(
      horizontal: RideSpacing.inset,
      vertical: RideSpacing.small,
    ),
    this.tabBarPadding = const EdgeInsets.symmetric(horizontal: 4),
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final club = ClubScope.customOf(context);
    if (club != null) {
      // Keep every label visible, even at large text sizes, and pair the
      // selected label with its button ink instead of tinting it as a link.
      return Padding(
        padding: margin,
        child: ColoredBox(
          color: scheme.primary,
          child: TabBar(
            controller: controller,
            padding: tabBarPadding,
            labelPadding: const EdgeInsets.symmetric(horizontal: 6),
            labelStyle: Theme.of(context).textTheme.titleSmall,
            labelColor: scheme.onSecondaryFixed,
            unselectedLabelColor: scheme.onPrimary,
            indicatorSize: TabBarIndicatorSize.tab,
            indicatorPadding: const EdgeInsets.only(top: 5),
            indicator: BoxDecoration(
              color: scheme.secondaryFixed,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(club.radius),
              ),
              border: Border(
                bottom: BorderSide(color: scheme.onSecondaryFixed, width: 3),
              ),
            ),
            dividerColor: scheme.outline,
            tabs: [
              for (final item in items)
                Tab(
                  height: keepLabelsVisible ? 48 : 44,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(item.label, maxLines: 1),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Container(
      color: Colors.transparent,
      alignment: Alignment.center,
      padding: margin,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(50),
        child: GlassBackdrop(
          sigma: blur ? 20 : null,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(50),
              color: blur
                  ? scheme.primaryContainer.withValues(alpha: .92)
                  : null,
              border: Border.all(
                color: scheme.onPrimary.withValues(alpha: 0.10),
                width: 1,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tabs = controller ?? DefaultTabController.of(context);
                final style = Theme.of(context).textTheme.titleSmall!;
                final direction = Directionality.of(context);
                final width =
                    constraints.maxWidth -
                    tabBarPadding.resolve(direction).horizontal;
                final compact = compactIndex != null;
                final stackedStyle = TextStyle(
                  fontFamily: style.fontFamily,
                  fontSize: 11,
                  height: 1.15,
                  fontVariations: const [FontVariation.weight(660)],
                );
                final scaler = MediaQuery.textScalerOf(context);
                final stacked =
                    compact &&
                    showCompactLabels &&
                    scaler.scale(11) <= 14 &&
                    items.every((item) {
                      final painter = TextPainter(
                        text: TextSpan(text: item.label, style: stackedStyle),
                        textDirection: direction,
                        textScaler: scaler,
                        maxLines: 1,
                      )..layout();
                      final fits = painter.width + 2 <= width / items.length;
                      painter.dispose();
                      return fits;
                    });
                // On narrow screens at large text sizes, trade icons for
                // labels before hiding the names of the other destinations.
                final textOnly = keepLabelsVisible && compact && !stacked;
                final base = compact ? 48.0 : 46.0;
                final room = (width - base * items.length).clamp(0.0, width);
                final labels = items.map((item) {
                  final label = compact && !textOnly
                      ? item.shortLabel ?? item.label
                      : item.label;
                  final painter = TextPainter(
                    text: TextSpan(
                      text: label,
                      style: textOnly ? stackedStyle : style,
                    ),
                    textDirection: direction,
                    textScaler: MediaQuery.textScalerOf(context),
                    maxLines: 1,
                  )..layout();
                  final size = painter.width.ceilToDouble() + (compact ? 6 : 0);
                  painter.dispose();
                  if (textOnly) return size + 6;
                  return size.clamp(0.0, compact ? room : room / items.length);
                }).toList();
                // Allocate more of the strip to longer names at large scales.
                final labelWidth = textOnly
                    ? labels.reduce((a, b) => a + b)
                    : 0.0;

                return AnimatedBuilder(
                  animation: tabs.animation!,
                  builder: (context, _) {
                    final indices = List<int>.generate(items.length, (i) => i);
                    final amounts = [
                      for (final i in indices)
                        MediaQuery.disableAnimationsOf(context)
                            ? (tabs.index == i ? 1.0 : 0.0)
                            : Curves.easeInOut.transform(_selection(tabs, i)),
                    ];
                    final widths = [
                      for (final i in indices)
                        textOnly
                            ? labels[i] * width / labelWidth
                            : stacked
                            ? width / items.length
                            : base + labels[i] * (compact ? amounts[i] : 1),
                    ];
                    // Share the gaps between neighbouring hit targets. Keep the
                    // outer edges fixed even when swiping between unequal labels.
                    final gap = items.length < 2
                        ? 0.0
                        : ((width - widths.reduce((a, b) => a + b)) /
                                  (items.length - 1))
                              .clamp(0.0, width);
                    return TabBar(
                      controller: tabs,
                      labelPadding: EdgeInsets.zero,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      dividerColor: Colors.transparent,
                      padding: tabBarPadding,
                      indicator: const BoxDecoration(),
                      labelColor: scheme.secondary,
                      unselectedLabelColor: scheme.onPrimary.withValues(
                        alpha: .78,
                      ),
                      labelStyle: style,
                      unselectedLabelStyle: style,
                      overlayColor: WidgetStateProperty.all(Colors.transparent),
                      splashFactory: NoSplash.splashFactory,
                      tabs: [
                        for (final (i, item) in items.indexed)
                          Padding(
                            padding: EdgeInsetsDirectional.only(
                              start: i == 0 ? 0 : gap / 2,
                              end: i == items.length - 1 ? 0 : gap / 2,
                            ),
                            child: Tab(
                              height: keepLabelsVisible ? 48 : 44,
                              child: Tooltip(
                                message: item.label,
                                excludeFromSemantics: true,
                                child: Semantics(
                                  label: item.label,
                                  excludeSemantics: true,
                                  child: Container(
                                    width: widths[i],
                                    height: stacked ? 40 : 36,
                                    decoration: _indicator(scheme, amounts[i]),
                                    child: textOnly
                                        ? Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                            ),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                item.label,
                                                style: stackedStyle,
                                                maxLines: 1,
                                              ),
                                            ),
                                          )
                                        : stacked
                                        ? Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            spacing: 2,
                                            children: [
                                              Icon(item.icon, size: 18),
                                              Text(
                                                item.label,
                                                style: stackedStyle,
                                                maxLines: 1,
                                              ),
                                            ],
                                          )
                                        : Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                item.icon,
                                                size: compact ? 20 : 16,
                                              ),
                                              if (!compact || amounts[i] > 0)
                                                _label(
                                                  item,
                                                  labels[i],
                                                  compact ? amounts[i] : 1,
                                                ),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _indicator(ColorScheme scheme, [double opacity = 1]) =>
      BoxDecoration(
        borderRadius: BorderRadius.circular(50),
        gradient: LinearGradient(
          colors: [
            scheme.secondary.withValues(alpha: .14 * opacity),
            scheme.secondary.withValues(alpha: .10 * opacity),
          ],
        ),
        border: Border.all(
          color: scheme.secondary.withValues(alpha: .30 * opacity),
          width: 1,
        ),
      );

  Widget _label(GlassTabItem item, double width, double amount) {
    final compact = compactIndex != null;
    final text = Text(
      compact ? item.shortLabel ?? item.label : item.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: amount,
      child: Transform.scale(
        scale: amount,
        alignment: AlignmentDirectional.centerStart,
        child: Opacity(
          opacity: const Interval(
            .35,
            1,
            curve: Curves.easeInOut,
          ).transform(amount),
          child: SizedBox(
            width: width + (compact ? 0 : 6),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 6),
              // Size against the full selected width, even during a swipe.
              // Only shrink the label when enlarged text would be clipped.
              child: compact && showCompactLabels
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: text,
                    )
                  : text,
            ),
          ),
        ),
      ),
    );
  }

  double _selection(TabController tabs, int index) {
    final position = tabs.animation!.value;
    // A direct tap can skip a tab. Only the two endpoints exchange labels.
    if (tabs.indexIsChanging && (tabs.index - tabs.previousIndex).abs() > 1) {
      final progress =
          ((position - tabs.previousIndex) / (tabs.index - tabs.previousIndex))
              .clamp(0.0, 1.0);
      if (index == tabs.previousIndex) return 1 - progress;
      return index == tabs.index ? progress : 0;
    }
    return (1 - (position - index).abs()).clamp(0.0, 1.0);
  }
}
