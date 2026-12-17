/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/theme/widgets/ride_trail.dart';
import 'package:hollybike/ui/widgets/slivers/glass_sliver_headers.dart';

import '../../../app/app_router.gr.dart';
import '../../../shared/utils/dates.dart';
import '../../types/minimal_event.dart';
import '../event_preview_card/event_preview_card.dart';

const _topBarGap = 5.0;
const _kMonthHeaderHeight = 52.0;

class EventSection {
  String title;
  List<MinimalEvent> events;

  EventSection({required this.title, required this.events});
}

class EventsSectionsList extends StatefulWidget {
  final List<MinimalEvent> events;
  final bool hasMore;
  final bool isNested;
  final ScrollController? controller;
  final ScrollPhysics physics;
  final bool prioritizeUpcomingFirst;
  final double extraBottomPadding;

  const EventsSectionsList({
    super.key,
    required this.events,
    required this.hasMore,
    this.isNested = false,
    this.controller,
    this.prioritizeUpcomingFirst = false,
    this.extraBottomPadding = 0,
    this.physics = const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    ),
  });

  @override
  State<EventsSectionsList> createState() => _EventsSectionsListState();
}

class _EventsSectionsListState extends State<EventsSectionsList>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 330),
  );

  @override
  void initState() {
    super.initState();
    _entrance.forward();
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  late final _initialIds = widget.events.take(4).map((e) => e.id).toList();

  @override
  Widget build(BuildContext context) {
    final sections = getEventSections(widget.events);
    // Stagger the initial viewport only. Recycled cards must be visible immediately.
    final reduced = MediaQuery.disableAnimationsOf(context);
    final scheme = Theme.of(context).colorScheme;

    // Scaffold already includes the app bar in padding.top. On a profile
    // the tabs take that role and their extent changes as the banner folds.
    final topInset = MediaQuery.paddingOf(context).top + _topBarGap;
    final tabs = widget.isNested
        ? NestedScrollView.sliverOverlapAbsorberHandleFor(context)
        : null;

    // With Scaffold.extendBody: true, MediaQuery.padding.bottom inside the body
    // includes the floating BottomBar height.
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final totalBottomPadding = bottomPadding + widget.extraBottomPadding;

    return CustomScrollView(
      controller: widget.controller,
      physics: widget.physics,
      slivers: [
        if (tabs == null)
          SliverPersistentHeader(
            pinned: true,
            delegate: PinnedSpacerHeaderDelegate(height: topInset),
          )
        else
          SliverLayoutBuilder(
            builder: (context, _) => SliverPersistentHeader(
              pinned: true,
              delegate: PinnedSpacerHeaderDelegate(height: tabs.layoutExtent!),
            ),
          ),

        // ── Month sections ────────────────────────────────────────────────
        ...sections.map(
          (section) => SliverMainAxisGroup(
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: GlassSectionHeaderDelegate(
                  title: section.title,
                  colorScheme: scheme,
                  height: _kMonthHeaderHeight,
                  trailing: section == sections.first
                      ? const SizedBox(
                          width: 144,
                          child: AspectRatio(
                            aspectRatio: 540 / 170,
                            child: RideTrail(),
                          ),
                        )
                      : null,
                ),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final event = section.events[index];

                  final card = EventPreviewCard(
                    key: ValueKey(event.id),
                    event: event,
                    onTap: (uniqueKey) =>
                        _navigateToEventDetails(context, event, uniqueKey),
                  );
                  final order = _initialIds.indexOf(event.id);
                  if (reduced || order < 0) return card;
                  return AnimatedBuilder(
                    animation: _entrance,
                    builder: (context, child) {
                      final value = Interval(
                        order * .08,
                        .76 + order * .08,
                        curve: Curves.easeOutCubic,
                      ).transform(_entrance.value);
                      return Transform.translate(
                        offset: Offset(0, 10 * (1 - value)),
                        child: Opacity(
                          opacity: .45 + .55 * value,
                          child: child,
                        ),
                      );
                    },
                    child: card,
                  );
                }, childCount: section.events.length),
              ),
              if (widget.hasMore && section == sections.last)
                const SliverToBoxAdapter(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 16.0),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                ),
            ],
          ),
        ),

        SliverToBoxAdapter(child: SizedBox(height: totalBottomPadding)),
      ],
    );
  }

  List<EventSection> getEventSections(List<MinimalEvent> events) {
    final sortedEvents = events;

    final sections = <EventSection>[];
    List<List<MinimalEvent>> groupedEvents = [];

    for (var i = 0; i < sortedEvents.length; i++) {
      final event = sortedEvents[i];

      final date = event.startDate.toLocal();
      final previous = i == 0 ? null : sortedEvents[i - 1].startDate.toLocal();
      if (previous == null ||
          date.month != previous.month ||
          date.year != previous.year) {
        groupedEvents.add([]);
      }

      groupedEvents.last.add(event);
    }

    for (var i = 0; i < groupedEvents.length; i++) {
      final events = groupedEvents[i];
      final title = getMonthWithDistantYear(events.first.startDate.toLocal());

      sections.add(EventSection(title: title, events: events));
    }

    return sections;
  }

  void _navigateToEventDetails(
    BuildContext context,
    MinimalEvent event,
    String uniqueKey,
  ) {
    context.router.push(
      EventDetailsRoute(event: event, animate: true, uniqueKey: uniqueKey),
    );
  }
}
