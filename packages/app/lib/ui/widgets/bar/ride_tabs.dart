import 'dart:math' as math;

import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'glass_tab_bar.dart';

/// Page navigation. Short sets fit across the width, longer lists and
/// magnified labels scroll without shrinking the text.
class RideTabs extends StatefulWidget {
  final List<String> labels;
  final String current;
  final ValueChanged<String> onChanged;
  final List<IconData>? icons;
  const RideTabs({
    super.key,
    required this.labels,
    required this.current,
    required this.onChanged,
    this.icons,
  }) : assert(icons == null || icons.length == labels.length);
  @override
  State<RideTabs> createState() => _RideTabsState();
}

class _RideTabsState extends State<RideTabs> with TickerProviderStateMixin {
  late TabController _controller;
  int get _index => math.max(0, widget.labels.indexOf(widget.current));
  Duration? _duration;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    if (_duration == duration) return;
    if (_duration != null) _controller.dispose();
    _duration = duration;
    _controller = _create();
  }

  TabController _create() => TabController(
    vsync: this,
    length: widget.labels.length,
    initialIndex: _index,
    animationDuration: _duration,
  );

  @override
  void didUpdateWidget(RideTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.length != widget.labels.length) {
      _controller.dispose();
      _controller = _create();
    } else if (_index != _controller.index) {
      _controller.animateTo(_index, duration: _duration);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final labels = widget.labels;
    final icons = widget.icons;
    void select(int i) {
      if (widget.current != labels[i]) widget.onChanged(labels[i]);
    }

    final stacked =
        icons != null &&
        labels.length <= 3 &&
        MediaQuery.sizeOf(context).width >= 375 &&
        MediaQuery.textScalerOf(context).scale(11) <= 12;

    return stacked
        ? GlassTabBar(
            controller: _controller,
            compactIndex: _index,
            showCompactLabels: true,
            keepLabelsVisible: true,
            items: [
              for (final (i, label) in labels.indexed)
                GlassTabItem(label: label, icon: icons[i]),
            ],
            onTap: select,
          )
        : Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: c.onPrimary.withValues(alpha: .12)),
            ),
            clipBehavior: Clip.antiAlias,
            child: TabBar(
              controller: _controller,
              onTap: select,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: const EdgeInsets.all(4),
              indicator: BoxDecoration(
                color: c.isClub ? c.secondary : c.secondaryContainer,
                borderRadius: BorderRadius.circular(28),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelColor: c.isClub ? c.onSecondary : c.onSecondaryContainer,
              unselectedLabelColor: c.onPrimaryContainer,
              tabs: [
                for (final label in labels)
                  Tab(
                    height: math.max(
                      46,
                      MediaQuery.textScalerOf(context).scale(23),
                    ),
                    text: label,
                  ),
              ],
            ),
          );
  }
}
