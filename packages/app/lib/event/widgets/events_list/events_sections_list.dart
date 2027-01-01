/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/theme/widgets/ride_trail.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/slivers/glass_sliver_headers.dart';

import '../../../app/app_router.gr.dart';
import '../../../shared/utils/dates.dart';
import '../../bloc/events_bloc/events_state.dart';
import '../../types/minimal_event.dart';
import '../event_preview_card/event_preview_card.dart';
import 'list_retry_tile.dart';

const _topBarGap = 5.0;
const _kMonthHeaderHeight = 52.0;

class EventSection {
  String title;
  List<MinimalEvent> events;
  int get month => events.first.startDate.toLocal().month;
  double start;

  EventSection({
    required this.title,
    required this.events,
    this.start = double.infinity,
  });
}

class EventsSectionsList extends StatefulWidget {
  final List<MinimalEvent> events;
  final bool hasMore;
  final bool loading;
  final EventListFailure? failure;
  final VoidCallback? onNextPageRequested, onRefreshRequested;
  final Widget? header;
  final bool isNested;
  final ScrollController? controller;
  final ScrollPhysics physics;
  final bool prioritizeUpcomingFirst;

  const EventsSectionsList({
    super.key,
    required this.events,
    required this.hasMore,
    this.loading = false,
    this.failure,
    this.onNextPageRequested,
    this.onRefreshRequested,
    this.header,
    this.isNested = false,
    this.controller,
    this.prioritizeUpcomingFirst = false,
    this.physics = const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    ),
  });

  @override
  State<EventsSectionsList> createState() => _EventsSectionsListState();
}

class _EventsSectionsListState extends State<EventsSectionsList>
    with TickerProviderStateMixin {
  final _distance = ValueNotifier(0.0);
  List<EventSection> _sections = [];
  final _measurements = ValueNotifier(0);
  bool _refreshPending = false;

  // Section offsets are known only after the preceding cards have laid out.
  // Refresh just the pinned header when pagination or text sizing moves them.
  void _measure(EventSection section, double start) {
    if (section.start == start) return;
    section.start = start;
    if (_refreshPending) return;
    _refreshPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshPending = false;
      if (mounted) _measurements.value++;
    });
  }

  late final _trail = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 330),
  );

  @override
  void initState() {
    super.initState();
    _entrance.forward();
    _trail.forward();
  }

  @override
  void dispose() {
    _distance.dispose();
    _measurements.dispose();
    _trail.dispose();
    _entrance.dispose();
    super.dispose();
  }

  late final _initialIds = widget.events.take(4).map((e) => e.id).toList();

  @override
  Widget build(BuildContext context) {
    final sections = getEventSections(widget.events);
    _sections = sections;
    // Stagger the initial viewport only. Recycled cards must be visible immediately.
    final reduced = MediaQuery.disableAnimationsOf(context);

    // Scaffold padding already accounts for the floating bottom bar.
    final insets = MediaQuery.paddingOf(context);
    final topInset = widget.isNested ? 0.0 : insets.top + _topBarGap;
    final list = CustomScrollView(
      controller: widget.controller,
      physics: widget.physics,
      slivers: [
        if (!widget.isNested)
          SliverPersistentHeader(
            pinned: true,
            delegate: PinnedSpacerHeaderDelegate(height: topInset),
          ),

        if (widget.failure == EventListFailure.refresh)
          SliverToBoxAdapter(
            child: ListRetryTile(
              message: 'Sorties non actualisées',
              onRetry: widget.onRefreshRequested,
            ),
          ),
        if (widget.header != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 10),
              child: widget.header,
            ),
          ),

        // ── Month sections ────────────────────────────────────────────────
        if (sections.isNotEmpty)
          _PinnedMonth(
            sections: sections,
            afterHero: widget.header != null,
            measurements: _measurements,
            distance: _distance,
            reveal: reduced ? kAlwaysCompleteAnimation : _trail,
          ),
        for (final section in sections) ...[
          if (section != sections.first)
            _divider(context, section, topInset, reduced),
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
                    child: Opacity(opacity: .45 + .55 * value, child: child),
                  );
                },
                child: card,
              );
            }, childCount: section.events.length),
          ),
        ],
        if (widget.failure == EventListFailure.more)
          SliverToBoxAdapter(
            child: ListRetryTile(
              message: 'Impossible de charger la suite',
              onRetry: widget.onNextPageRequested,
            ),
          )
        else if (widget.loading && (widget.hasMore || widget.events.isEmpty))
          const SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: CircularProgressIndicator(
                  semanticsLabel: 'Chargement des sorties',
                ),
              ),
            ),
          )
        else if (widget.hasMore &&
            widget.failure == null &&
            widget.onNextPageRequested != null)
          SliverToBoxAdapter(
            child: Center(
              child: TextButton.icon(
                onPressed: widget.onNextPageRequested,
                icon: const Icon(Icons.expand_more_rounded),
                label: const Text('Voir la suite'),
              ),
            ),
          ),

        SliverToBoxAdapter(
          child: SizedBox(height: insets.bottom + RideSpacing.gap),
        ),
      ],
    );
    if (!widget.isNested) return list;

    // On profiles the tabs live in the outer viewport. Read their measured
    // height after layout and pin months inside the space below them.
    final tabs = NestedScrollView.sliverOverlapAbsorberHandleFor(context);
    return LayoutBuilder(
      builder: (context, _) => Padding(
        padding: EdgeInsets.only(top: tabs.layoutExtent!),
        child: list,
      ),
    );
  }

  Widget _divider(
    BuildContext context,
    EventSection section,
    double topInset,
    bool reduced,
  ) {
    final label = SliverPersistentHeader(
      delegate: GlassSectionHeaderDelegate(
        title: section.title,
        colorScheme: Theme.of(context).colorScheme,
        height: _kMonthHeaderHeight,
      ),
    );
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final start = constraints.precedingScrollExtent - topInset;
        _measure(section, start);
        // Fade the plain divider as it slides under the pinned title.
        final remaining = start - _distance.value;
        if (remaining <= 0) {
          return const SliverToBoxAdapter(
            child: SizedBox(height: _kMonthHeaderHeight),
          );
        }
        return SliverOpacity(
          opacity: reduced
              ? 1
              : (remaining / _kMonthHeaderHeight).clamp(0.0, 1.0),
          sliver: label,
        );
      },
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

      // Reuse measured positions until the new layout arrives. Appending a
      // page must not briefly switch the pinned month back to the first one.
      final previous = _sections.elementAtOrNull(i);
      sections.add(
        EventSection(
          title: title,
          events: events,
          start: previous?.events.first.id == events.first.id
              ? previous!.start
              : double.infinity,
        ),
      );
    }

    if (sections.isNotEmpty) sections.first.start = 0;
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

class _PinnedMonth extends StatelessWidget {
  final List<EventSection> sections;
  final bool afterHero;
  final ValueNotifier<int> measurements;
  final ValueNotifier<double> distance;
  final Animation<double> reveal;

  const _PinnedMonth({
    required this.sections,
    required this.afterHero,
    required this.measurements,
    required this.distance,
    required this.reveal,
  });

  @override
  Widget build(BuildContext context) {
    final position = Scrollable.of(context, axis: Axis.vertical).position;
    final scheme = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ListenableBuilder(
      listenable: measurements,
      builder: (context, _) {
        var current = -1;
        late Widget header;
        return SliverLayoutBuilder(
          builder: (context, constraints) {
            final scroll = position.pixels.clamp(0.0, double.infinity);
            distance.value = scroll;
            final index = sections.lastIndexWhere((s) => s.start <= scroll);
            if (current == index) return header;
            current = index;
            final section = sections[index];
            final next = sections.elementAtOrNull(index + 1);
            header = SliverPersistentHeader(
              pinned: true,
              delegate: GlassSectionHeaderDelegate(
                title: section.title,
                animateTitle: true,
                trailingWhenPinned: afterHero,
                colorScheme: scheme,
                height: _kMonthHeaderHeight,
                trailing: SizedBox(
                  width: 144,
                  child: AspectRatio(
                    aspectRatio: 540 / 170,
                    child: RideTrail.month(
                      month: section.month,
                      nextMonth: reduced ? null : next?.month,
                      nextStart: next?.start ?? double.infinity,
                      distance: distance,
                      reveal: reveal,
                    ),
                  ),
                ),
              ),
            );
            return header;
          },
        );
      },
    );
  }
}
