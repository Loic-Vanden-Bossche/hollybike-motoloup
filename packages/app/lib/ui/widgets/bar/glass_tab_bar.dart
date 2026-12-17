/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:ui';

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
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
              color: scheme.primary.withValues(alpha: 0.60),
              border: Border.all(
                color: scheme.onPrimary.withValues(alpha: 0.10),
                width: 1,
              ),
            ),
            child: TabBar(
              controller: controller,
              labelPadding: compactIndex == null
                  ? null
                  : const EdgeInsets.symmetric(horizontal: 10),
              isScrollable: isScrollable,
              tabAlignment: isScrollable ? tabAlignment : null,
              dividerColor: Colors.transparent,
              padding: tabBarPadding,
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorPadding: const EdgeInsets.symmetric(vertical: 5),
              indicator: BoxDecoration(
                borderRadius: BorderRadius.circular(50),
                gradient: LinearGradient(
                  colors: [
                    scheme.secondary.withValues(alpha: .24),
                    scheme.secondary.withValues(alpha: .10),
                  ],
                ),
                border: Border.all(
                  color: scheme.secondary.withValues(alpha: 0.30),
                  width: 1,
                ),
              ),
              labelColor: scheme.brightness == Brightness.dark
                  ? scheme.secondary
                  : const Color(0xff105c61),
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
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              item.icon,
                              size: compactIndex == null ? 16 : 20,
                            ),
                            if (compactIndex == null ||
                                compactIndex == index) ...[
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: compactIndex == null
                                      ? double.infinity
                                      : (MediaQuery.sizeOf(context).width - 176)
                                            .clamp(72, 300),
                                ),
                                child: Text(
                                  compactIndex == null
                                      ? item.label
                                      : item.shortLabel ?? item.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        ),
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
}
