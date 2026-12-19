/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/widgets/events_list/events_sections_list.dart';

import '../../home/home_agenda.dart';
import '../../types/minimal_event.dart';

class EventsList extends StatefulWidget {
  final List<MinimalEvent> events;
  final void Function() onNextPageRequested;
  final void Function() onRefreshRequested;
  final bool hasMore;
  final bool prioritizeUpcomingFirst;
  final bool discovery;
  final VoidCallback? explore;

  const EventsList({
    super.key,
    required this.events,
    required this.onNextPageRequested,
    required this.onRefreshRequested,
    required this.hasMore,
    this.prioritizeUpcomingFirst = false,
    this.discovery = false,
    this.explore,
  });

  @override
  State<EventsList> createState() => _EventsListState();
}

class _EventsListState extends State<EventsList> {
  late final ScrollController _scrollController;

  @override
  Widget build(BuildContext context) {
    Widget sections(Widget? header, List<MinimalEvent> events) =>
        EventsSectionsList(
          events: events,
          header: header,
          hasMore: widget.hasMore,
          controller: _scrollController,
          prioritizeUpcomingFirst: widget.prioritizeUpcomingFirst,
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: widget.prioritizeUpcomingFirst || widget.discovery
          ? HomeAgenda(
              events: widget.events,
              personal: widget.prioritizeUpcomingFirst,
              explore: widget.explore,
              refresh: widget.onRefreshRequested,
              builder: sections,
            )
          : sections(null, widget.events),
    );
  }

  @override
  void dispose() {
    super.dispose();
    _scrollController.dispose();
  }

  @override
  void initState() {
    super.initState();

    _scrollController = ScrollController();
    _scrollController.addListener(() {
      var nextPageTrigger = 0.8 * _scrollController.position.maxScrollExtent;

      if (_scrollController.position.pixels > nextPageTrigger) {
        widget.onNextPageRequested();
      }
    });
  }
}
