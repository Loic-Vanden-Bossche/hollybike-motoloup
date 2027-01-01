import 'dart:math' as math;

import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import '../modal/ride_sheet.dart';
import 'glass_tab_bar.dart';

/// Page navigation. Short sets fit across the width, longer lists and
/// magnified labels can be reached by scrolling or through the section list.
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
  final _active = GlobalKey();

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

  Future<void> _openSections() async {
    if (ModalRoute.isCurrentOf(context) == false) return;
    final labels = widget.labels;
    final current = widget.current;
    final icons = widget.icons;
    final choice = await showRideSheet<String>(
      context: context,
      builder: (sheet) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const RideSheetHeader(
              title: 'Rubriques',
              icon: Icons.format_list_bulleted_rounded,
            ),
            for (final (i, label) in labels.indexed)
              RideSheetOption(
                title: label,
                icon: icons?[i],
                selected: label == current,
                onTap: () => Navigator.pop(sheet, label),
              ),
          ],
        ),
      ),
    );
    // Workshop sections can change during a refresh. Never select a tab
    // by its former index or override a newer navigation.
    if (!mounted ||
        choice == null ||
        widget.current != current ||
        !widget.labels.contains(choice)) {
      return;
    }
    if (choice != current) {
      widget.onChanged(choice);
    } else if (_active.currentContext case final tab? when tab.mounted) {
      await Scrollable.ensureVisible(tab, alignment: .5, duration: _duration!);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final theme = Theme.of(context);
      final c = theme.colorScheme;
      final labels = widget.labels;
      final icons = widget.icons;
      final scaler = MediaQuery.textScalerOf(context);
      void select(int i) {
        if (widget.current != labels[i]) widget.onChanged(labels[i]);
      }

      if (icons != null &&
          labels.length <= 3 &&
          box.maxWidth >= 375 &&
          scaler.scale(11) <= 12) {
        return GlassTabBar(
          controller: _controller,
          compactIndex: _index,
          showCompactLabels: true,
          keepLabelsVisible: true,
          items: [
            for (final (i, label) in labels.indexed)
              GlassTabItem(label: label, icon: icons[i]),
          ],
          onTap: select,
        );
      }

      const margin = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
      const padding = EdgeInsets.all(4);
      const labelPadding = EdgeInsets.symmetric(horizontal: 12);
      final labelStyle = theme.textTheme.titleSmall!.copyWith(
        fontWeight: FontWeight.w700,
      );
      final available =
          box.maxWidth - margin.horizontal - padding.horizontal - 2;
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      );
      double total = 0;
      for (final label in labels) {
        painter.text = TextSpan(text: label, style: labelStyle);
        painter.layout();
        total += painter.width.ceil() + labelPadding.horizontal;
      }
      painter.dispose();
      final overflow = total > available;
      const menuWidth = 52.0;
      final maxLabelWidth = math.max(
        1.0,
        available - labelPadding.horizontal - (overflow ? menuWidth : 0),
      );
      // Center the active tab between two whole neighbours where they
      // fit. Preserve natural widths for magnified text and small screens.
      final viewport = available - menuWidth;
      final slots = viewport >= scaler.scale(470) ? 5 : 3;
      final slot =
          overflow &&
              labels.length > slots &&
              viewport >= scaler.scale(94) * slots
          ? viewport / slots
          : null;
      final bar = TabBar(
        // Re-center the active page after rotation or a text-size change.
        key: ValueKey((maxLabelWidth, scaler)),
        controller: _controller,
        onTap: select,
        isScrollable: true,
        tabAlignment: overflow ? TabAlignment.start : TabAlignment.center,
        padding: padding,
        labelPadding: slot == null ? labelPadding : EdgeInsets.zero,
        labelStyle: labelStyle,
        unselectedLabelStyle: labelStyle,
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
              key: label == widget.current ? _active : null,
              height: math.max(46, scaler.scale(23)),
              child: Container(
                width: slot,
                padding: slot == null
                    ? null
                    : const EdgeInsets.symmetric(horizontal: 4),
                constraints: BoxConstraints(maxWidth: maxLabelWidth),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
              ),
            ),
        ],
      );
      return Container(
        margin: margin,
        decoration: BoxDecoration(
          color: c.primaryContainer,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: c.onPrimary.withValues(alpha: .12)),
        ),
        clipBehavior: Clip.antiAlias,
        child: !overflow
            ? bar
            : Row(
                children: [
                  Expanded(
                    child: Container(
                      foregroundDecoration: slot != null
                          ? null
                          : BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  c.primaryContainer,
                                  c.primaryContainer.withValues(alpha: 0),
                                  c.primaryContainer.withValues(alpha: 0),
                                  c.primaryContainer,
                                ],
                                stops: const [0, .05, .95, 1],
                              ),
                            ),
                      child: bar,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: IconButton(
                      tooltip: 'Toutes les rubriques',
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(48),
                        backgroundColor: c.secondary.withValues(alpha: .11),
                        foregroundColor: c.secondary,
                      ),
                      icon: const Icon(Icons.format_list_bulleted_rounded),
                      onPressed: _openSections,
                    ),
                  ),
                ],
              ),
      );
    },
  );
}
