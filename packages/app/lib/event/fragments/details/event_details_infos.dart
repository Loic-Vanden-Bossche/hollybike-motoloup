/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:hollybike/season/season.dart';
import 'package:hollybike/event/practice/step_practice.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/widgets/details/event_details_description.dart';
import 'package:hollybike/event/widgets/expenses/expenses_preview_card.dart';
import 'package:hollybike/event/widgets/journey/timeline/journey_timeline.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card.dart';

import '../../../app/app_router.gr.dart';

import '../../home/departure.dart';
import '../../member/rally.dart';

import 'package:hollybike/ui/widgets/ride_actions.dart';

import '../../waitlist/registration.dart';
import '../../../journey/service/journey_repository.dart';
import '../../bloc/event_details_bloc/event_details_bloc.dart';
import '../../bloc/event_details_bloc/event_details_event.dart';
import '../../bloc/event_journey_bloc/event_journey_bloc.dart';
import '../../services/event/event_repository.dart';
import '../../types/event_details.dart';
import '../../types/event_status_state.dart';
import '../../widgets/details/event_summary_card.dart';
import '../../widgets/details/personal_journey.dart';
import '../../widgets/details/event_details_scroll_wrapper.dart';
import '../../widgets/details/event_join_button.dart';
import '../../widgets/details/event_participations_preview.dart';
import '../../widgets/details/status/event_status_feed.dart';

class EventDetailsInfos extends StatefulWidget {
  final EventDetails eventDetails;
  final VoidCallback onPhotos;
  final EventSummaryRequest? summary;
  final VoidCallback? onGroup;
  final void Function(int stepId) onViewOnMap;

  const EventDetailsInfos({
    super.key,
    required this.eventDetails,
    required this.onViewOnMap,
    required this.onPhotos,
    this.onGroup,
    this.summary,
  });

  @override
  State<EventDetailsInfos> createState() => _EventDetailsInfosState();
}

class _EventDetailsInfosState extends State<EventDetailsInfos> {
  final _content = GlobalKey();
  final _itinerary = GlobalKey();
  EventDetails get eventDetails => widget.eventDetails;

  void _showItinerary() {
    final target = _itinerary.currentContext;
    if (target == null) return;
    // Only drive the inner position. Asking both nested scrollables to reveal
    // the same widget makes the outer animation cancel the inner one.
    final position = Scrollable.of(target).position;
    final box = target.findRenderObject() as RenderBox;
    final offset = box
        .localToGlobal(
          Offset.zero,
          ancestor: _content.currentContext!.findRenderObject(),
        )
        .dy;
    final to = offset.clamp(0.0, position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(to);
    } else {
      position.animateTo(
        to,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = eventDetails.event;
    final finished = event.status == EventStatusState.finished;
    final hasSummary = finished || event.status == EventStatusState.now;
    final hasExpenses =
        eventDetails.expenses != null && eventDetails.totalExpense != null;
    final scheduled = event.status == EventStatusState.scheduled;
    final registration =
        event.status == EventStatusState.scheduled ||
            event.status == EventStatusState.now ||
            event.status == EventStatusState.pending && eventDetails.isOrganizer
        ? RideRegistration(
            key: ValueKey((
              event.id,
              eventDetails.isParticipating,
              eventDetails.previewParticipantsCount,
              event.status,
            )),
            event: event.id,
            roster: (managed) => _participants(context, managed: managed),
          )
        : _participants(context);
    final about = [
      if (event.description?.trim().isNotEmpty ?? false) ...[
        const SizedBox(height: RideSpacing.section),
        const EventSectionTitle('À PROPOS'),
        const SizedBox(height: RideSpacing.gap),
        EventDetailsDescription(description: event.description),
      ],
    ];
    // Give the itinerary shortcut room to clear the last summary row
    // under the pinned tabs.
    final bottom = hasSummary && eventDetails.journeySteps.isNotEmpty
        ? RideSpacing.fabClearance
        : RideSpacing.section;
    return EventDetailsTabScrollWrapper(
      scrollViewKey: 'event_details_infos_${event.id}',
      child: Padding(
        padding: EventDetailsTabScrollWrapper.contentPadding(
          context,
          bottom: bottom,
        ),
        child: Column(
          key: _content,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PracticeCard(eventDetails),
            if (eventDetails.canJoin) ...[
              registration,
              const SizedBox(height: RideSpacing.gap),
            ],
            EventStatusFeed(eventDetails: eventDetails),
            if (eventDetails.isParticipating) ...[
              if (scheduled) ...[
                const SizedBox(height: RideSpacing.section),
                const EventSectionTitle('AVANT LE DÉPART'),
              ],
              const SizedBox(height: RideSpacing.gap),
              DeparturePanel(
                details: eventDetails,
                onMap: widget.onViewOnMap,
                onArrival: () =>
                    context.read<EventDetailsBloc>().add(LoadEventDetails()),
              ),
              if (finished) const SizedBox(height: RideSpacing.gap),
            ],
            if (finished && eventDetails.isParticipating)
              PersonalJourney(details: eventDetails, onPhotos: widget.onPhotos),
            if (hasSummary) ...[
              if (!finished) const SizedBox(height: RideSpacing.gap),
              EventSummaryCard(
                request: widget.summary,
                details: eventDetails,
                onParticipants: _showParticipants,
                onSteps: eventDetails.journeySteps.isEmpty
                    ? null
                    : _showItinerary,
                onPhotos: widget.onPhotos,
                onExpenses:
                    hasExpenses || (!finished && eventDetails.isParticipating)
                    ? () => ExpensesPreviewCard.open(context, event.id)
                    : null,
              ),
            ],
            if (eventDetails.isParticipating &&
                event.status != EventStatusState.canceled &&
                event.activity != 'moto')
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.groups_outlined),
                    label: const Text('Séances du club'),
                    onPressed: () => openSeasonClub(context, event: event.id),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.emoji_events_outlined),
                    label: const Text('Défis'),
                    onPressed: () =>
                        openSeasonClub(context, event: event.id, tab: 'Défis'),
                  ),
                ],
              ),
            if (!finished && !eventDetails.canJoin) ...[
              const SizedBox(height: RideSpacing.section),
              const EventSectionTitle('PARTICIPANTS'),
              const SizedBox(height: RideSpacing.gap),
              registration,
            ],
            if (eventDetails.isParticipating &&
                event.status != EventStatusState.canceled &&
                (event.status != EventStatusState.pending ||
                    eventDetails.isOrganizer)) ...[
              const SizedBox(height: RideSpacing.section),
              const EventSectionTitle('Programme'),
              const SizedBox(height: RideSpacing.gap),
              RideActions(
                children: [
                  RideAction(
                    label: 'Rallye',
                    detail: const Text('Énigmes, passages et entraide'),
                    icon: Icons.explore_outlined,
                    onTap: () => RallyPage.open(context, eventDetails),
                  ),
                ],
              ),
            ],
            if (!finished) ...about,

            // ── ITINÉRAIRE ───────────────────────────────────────
            if (eventDetails.journeySteps.isNotEmpty ||
                eventDetails.canEditJourney) ...[
              const SizedBox(height: RideSpacing.section),
              BlocProvider<EventJourneyBloc>(
                create: (context) => EventJourneyBloc(
                  journeyRepository: RepositoryProvider.of<JourneyRepository>(
                    context,
                  ),
                  eventRepository: RepositoryProvider.of<EventRepository>(
                    context,
                  ),
                ),
                child: JourneyTimeline(
                  key: _itinerary,
                  eventDetails: eventDetails,
                  onViewOnMap: widget.onViewOnMap,
                ),
              ),
            ],

            if (finished) ...about,

            // ── MÉTÉO ────────────────────────────────────────────
            if (!finished &&
                event.status != EventStatusState.canceled &&
                WeatherForecastCard.canShow(eventDetails)) ...[
              const SizedBox(height: RideSpacing.section),
              const EventSectionTitle('CONDITIONS DE ROUTE'),
              const SizedBox(height: RideSpacing.gap),
              WeatherForecastCard(eventDetails: eventDetails),
            ],

            // ── DÉPENSES ─────────────────────────────────────────
            if (!hasSummary &&
                (hasExpenses || eventDetails.isParticipating)) ...[
              const SizedBox(height: RideSpacing.section),
              const EventSectionTitle('DÉPENSES'),
              const SizedBox(height: RideSpacing.gap),
              if (hasExpenses)
                ExpensesPreviewCard(eventDetails: eventDetails)
              else
                OutlinedButton.icon(
                  onPressed: () => ExpensesPreviewCard.open(context, event.id),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Mes remboursements'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  void _showParticipants() {
    if (widget.onGroup != null) {
      widget.onGroup!();
      return;
    }
    context.router.push(
      EventParticipationsRoute(
        eventDetails: eventDetails,
        participationPreview: eventDetails.previewParticipants,
        eventDetailsBloc: context.read<EventDetailsBloc>(),
      ),
    );
  }

  Widget _participants(BuildContext context, {bool managed = false}) {
    final preview = EventParticipationsPreview(
      event: eventDetails.event,
      previewParticipants: eventDetails.previewParticipants,
      previewParticipantsCount: eventDetails.previewParticipantsCount,
      onTap: _showParticipants,
    );
    if (!eventDetails.isParticipating && (managed || !eventDetails.canJoin)) {
      return preview;
    }
    final action = EventJoinButton(
      isJoined: eventDetails.isParticipating,
      canJoin: eventDetails.canJoin,
      onJoin: _onJoin,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final textSize = MediaQuery.textScalerOf(context).scale(12);
        if (constraints.maxWidth < 100 + 17 * textSize) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              preview,
              const SizedBox(height: RideSpacing.gap),
              if (eventDetails.isParticipating)
                Align(alignment: AlignmentDirectional.centerEnd, child: action)
              else
                action,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: preview),
            const SizedBox(width: RideSpacing.gap),
            action,
          ],
        );
      },
    );
  }

  void _onJoin(BuildContext context) {
    context.read<EventDetailsBloc>().add(JoinEvent());
  }
}
