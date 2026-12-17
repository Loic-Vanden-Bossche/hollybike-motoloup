/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/widgets/details/event_details_description.dart';
import 'package:hollybike/event/widgets/expenses/expenses_preview_card.dart';
import 'package:hollybike/event/widgets/journey/timeline/journey_timeline.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card.dart';

import '../../../app/app_router.gr.dart';
import '../../../journey/service/journey_repository.dart';
import '../../bloc/event_details_bloc/event_details_bloc.dart';
import '../../bloc/event_details_bloc/event_details_event.dart';
import '../../bloc/event_journey_bloc/event_journey_bloc.dart';
import '../../services/event/event_repository.dart';
import '../../types/event_details.dart';
import '../../types/event_status_state.dart';
import '../../widgets/details/event_summary_card.dart';
import '../../widgets/details/event_details_scroll_wrapper.dart';
import '../../widgets/details/event_join_button.dart';
import '../../widgets/details/event_participations_preview.dart';
import '../../widgets/details/status/event_status_feed.dart';

class EventDetailsInfos extends StatelessWidget {
  final EventDetails eventDetails;
  final void Function(int stepId) onViewOnMap;

  const EventDetailsInfos({
    super.key,
    required this.eventDetails,
    required this.onViewOnMap,
  });

  @override
  Widget build(BuildContext context) {
    final event = eventDetails.event;
    final bottom = eventDetails.isOrganizer
        ? RideSpacing.fabClearance
        : RideSpacing.section;
    return EventDetailsTabScrollWrapper(
      scrollViewKey: 'event_details_infos_${event.id}',
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          RideSpacing.inset,
          0,
          RideSpacing.inset,
          bottom + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EventStatusFeed(eventDetails: eventDetails),
            const SizedBox(height: RideSpacing.inset),

            if (event.status == EventStatusState.finished ||
                event.status == EventStatusState.now)
              EventSummaryCard(details: eventDetails),

            // ── PARTICIPANTS ─────────────────────────────────────
            _sectionLabel(context, 'PARTICIPANTS'),
            const SizedBox(height: RideSpacing.gap),
            _participants(context),
            if (event.description?.trim().isNotEmpty ?? false) ...[
              const SizedBox(height: RideSpacing.gap),
              EventDetailsDescription(description: event.description),
            ],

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
                  eventDetails: eventDetails,
                  onViewOnMap: onViewOnMap,
                ),
              ),
            ],

            // ── MÉTÉO ────────────────────────────────────────────
            if (eventDetails.journey?.destination != null) ...[
              const SizedBox(height: RideSpacing.section),
              _sectionLabel(context, 'MÉTÉO'),
              const SizedBox(height: RideSpacing.gap),
              WeatherForecastCard(eventDetails: eventDetails),
            ],

            // ── DÉPENSES ─────────────────────────────────────────
            if (eventDetails.expenses != null ||
                eventDetails.totalExpense != null) ...[
              const SizedBox(height: RideSpacing.section),
              _sectionLabel(context, 'DÉPENSES'),
              const SizedBox(height: RideSpacing.gap),
              ExpensesPreviewCard(eventDetails: eventDetails),
            ],
          ],
        ),
      ),
    );
  }

  Widget _participants(BuildContext context) {
    final preview = EventParticipationsPreview(
      event: eventDetails.event,
      previewParticipants: eventDetails.previewParticipants,
      previewParticipantsCount: eventDetails.previewParticipantsCount,
      onTap: () => context.router.push(
        EventParticipationsRoute(
          eventDetails: eventDetails,
          participationPreview: eventDetails.previewParticipants,
          eventDetailsBloc: context.read<EventDetailsBloc>(),
        ),
      ),
    );
    if (!eventDetails.isParticipating && !eventDetails.canJoin) return preview;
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

  Widget _sectionLabel(BuildContext context, String label) {
    final scheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: scheme.secondary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: scheme.secondary.withValues(alpha: 0.8),
            fontSize: 10,
            fontVariations: const [FontVariation.weight(700)],
            letterSpacing: 1.5,
          ),
        ),
      ],
    );
  }

  void _onJoin(BuildContext context) {
    context.read<EventDetailsBloc>().add(JoinEvent());
  }
}
