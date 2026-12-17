/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:ui';

import 'package:hollybike/theme/spacing.dart';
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
  final bool isScrollable;
  final int? compactIndex;
  final TabAlignment? tabAlignment;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry tabBarPadding;

  const GlassTabBar({
    super.key,
    this.controller,
    this.compactIndex,
    required this.items,
    this.isScrollable = false,
    this.tabAlignment,
    this.margin = const EdgeInsets.symmetric(
      horizontal: RideSpacing.inset,
      vertical: RideSpacing.small,
    ),
    this.tabBarPadding = const EdgeInsets.symmetric(horizontal: 4),
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      color: Colors.transparent,
      alignment: Alignment.center,
      padding: margin,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(50),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(50),
              color: scheme.primaryContainer.withValues(alpha: .92),
              border: Border.all(
                color: scheme.onPrimary.withValues(alpha: 0.10),
                width: 1,
              ),
            ),
            child: TabBar(
              controller: controller,
              labelPadding: compactIndex == null ? null : EdgeInsets.zero,
              isScrollable: isScrollable,
              tabAlignment: isScrollable ? tabAlignment : null,
              dividerColor: Colors.transparent,
              padding: tabBarPadding,
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorPadding: const EdgeInsets.symmetric(vertical: 5),
              indicator: compactIndex == null
                  ? _indicator(scheme)
                  : const BoxDecoration(),
              labelColor: scheme.secondary,
              unselectedLabelColor: scheme.onPrimary.withValues(alpha: 0.78),
              labelStyle: Theme.of(context).textTheme.titleSmall,
              unselectedLabelStyle: Theme.of(context).textTheme.titleSmall,
              overlayColor: WidgetStateProperty.all(Colors.transparent),
              splashFactory: NoSplash.splashFactory,
              tabs: [
                for (final (index, item) in items.indexed)
                  Tab(
                    height: 44,
                    child: Tooltip(
                      message: item.label,
                      excludeFromSemantics: true,
                      child: Semantics(
                        label: item.label,
                        excludeSemantics: true,
                        child: compactIndex == null
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(item.icon, size: 16),
                                  const SizedBox(width: 6),
                                  Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              )
                            : _compactTab(context, index, item, scheme),
                      ),
                    ),
                  ),
              ],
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

  Widget _compactTab(
    BuildContext context,
    int index,
    GlassTabItem item,
    ColorScheme scheme,
  ) {
    final tabs = controller ?? DefaultTabController.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final available = MediaQuery.sizeOf(context).width - 56;
    final tabWidth = ((available - 112) / items.length).clamp(40.0, 64.0);
    final maxWidth = (available - tabWidth * items.length).clamp(72.0, 300.0);

    // Keep the pill attached to its contents as the tab widths change.
    return AnimatedBuilder(
      animation: tabs.animation!,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 6),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Text(
            item.shortLabel ?? item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      builder: (context, label) {
        final amount = reduced
            ? (tabs.index == index ? 1.0 : 0.0)
            : Curves.easeInOut.transform(_selection(tabs, index));
        return DecoratedBox(
          decoration: _indicator(scheme, amount),
          child: Container(
            height: 36,
            padding: EdgeInsets.symmetric(horizontal: (tabWidth - 20) / 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(item.icon, size: 20),
                if (amount > 0)
                  Align(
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
                        child: label,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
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
