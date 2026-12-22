/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/widgets/details/event_details_description.dart';
import 'package:hollybike/event/widgets/expenses/expenses_preview_card.dart';
import 'package:hollybike/event/widgets/journey/timeline/journey_timeline.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card.dart';

import '../../../app/app_router.gr.dart';

import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/profile/rider/maintenance/departure_maintenance.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';

import '../../trip/trip.dart';
import '../../waitlist/registration.dart';
import '../../trip/trip_page.dart';
import '../../group/ride_group.dart';
import '../../../journey/service/journey_repository.dart';
import '../../bloc/event_details_bloc/event_details_bloc.dart';
import '../../bloc/event_details_bloc/event_details_event.dart';
import '../../bloc/event_journey_bloc/event_journey_bloc.dart';
import '../../group/ride_group_screen.dart';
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
  final VoidCallback? onGroup;
  final void Function(int stepId) onViewOnMap;

  const EventDetailsInfos({
    super.key,
    required this.eventDetails,
    required this.onViewOnMap,
    required this.onPhotos,
    this.onGroup,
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
    final session = context.select((AuthBloc? b) => b?.state.authSession?.key);
    final library = context.select<OfflineLibrary?, bool>(
      (l) => session != null && l?.session == session && !l!.closed,
    );
    final step =
        eventDetails.journeySteps
            .where((s) => s.id == eventDetails.currentStepId || s.isCurrent)
            .firstOrNull ??
        eventDetails.journeySteps.firstOrNull;
    final file = step == null
        ? eventDetails.currentJourney?.file
        : step.journey.file;
    final preparation = [
      if (scheduled && session != null && context.read<DioClient?>() != null)
        DepartureMaintenance(details: eventDetails),
      if (scheduled && RideMap.supported && file != null && file.isNotEmpty)
        RideAction(
          icon: Icons.local_gas_station_outlined,
          label: 'Prévoir le plein',
          detail: Text(
            step != null && eventDetails.journeySteps.length > 1
                ? 'Stations · ${step.name ?? 'Étape ${step.position}'}'
                : 'Stations et détours sur le trajet',
          ),
          onTap: () => FuelButton.open(
            context,
            along: true,
            fileUrl: file,
            title: step?.name ?? event.name,
          ),
        ),
      if (library && multiDay(event))
        TripLink(details: eventDetails, onMap: widget.onViewOnMap),
      if (library && (scheduled || event.status == EventStatusState.now))
        OfflineLink(event: event.id, details: eventDetails),
    ];
    final about = [
      if (event.description?.trim().isNotEmpty ?? false) ...[
        const SizedBox(height: RideSpacing.section),
        _sectionLabel(context, 'À PROPOS'),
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
        padding: EdgeInsets.fromLTRB(
          RideSpacing.inset,
          0,
          RideSpacing.inset,
          bottom + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Column(
          key: _content,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EventStatusFeed(eventDetails: eventDetails),
            if (eventDetails.isParticipating && preparation.isNotEmpty) ...[
              if (scheduled) ...[
                const SizedBox(height: RideSpacing.section),
                _sectionLabel(context, 'AVANT LE DÉPART'),
              ],
              const SizedBox(height: RideSpacing.gap),
              RideActions(children: preparation),
              if (finished) const SizedBox(height: RideSpacing.gap),
            ],
            if (finished && eventDetails.isParticipating)
              PersonalJourney(details: eventDetails, onPhotos: widget.onPhotos),
            if (hasSummary) ...[
              if (!finished) const SizedBox(height: RideSpacing.gap),
              EventSummaryCard(
                details: eventDetails,
                onParticipants: _showParticipants,
                onSteps: eventDetails.journeySteps.isEmpty
                    ? null
                    : _showItinerary,
                onPhotos: widget.onPhotos,
                onExpenses: hasExpenses || eventDetails.isParticipating
                    ? () => ExpensesPreviewCard.open(context, event.id)
                    : null,
              ),
            ],
            if (!finished) ...[
              const SizedBox(height: RideSpacing.section),
              _sectionLabel(context, 'PARTICIPANTS'),
              const SizedBox(height: RideSpacing.gap),
              if (event.status == EventStatusState.scheduled ||
                  event.status == EventStatusState.now ||
                  event.status == EventStatusState.pending &&
                      eventDetails.isOrganizer)
                RideRegistration(
                  key: ValueKey((
                    event.id,
                    eventDetails.isParticipating,
                    eventDetails.previewParticipantsCount,
                    event.status,
                  )),
                  event: event.id,
                  roster: (managed) => _participants(context, managed: managed),
                )
              else
                _participants(context),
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
              _sectionLabel(context, 'CONDITIONS DE ROUTE'),
              const SizedBox(height: RideSpacing.gap),
              WeatherForecastCard(eventDetails: eventDetails),
            ],

            // ── DÉPENSES ─────────────────────────────────────────
            if (!hasSummary &&
                (hasExpenses || eventDetails.isParticipating)) ...[
              const SizedBox(height: RideSpacing.section),
              _sectionLabel(context, 'DÉPENSES'),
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

  Widget _sectionLabel(BuildContext context, String label) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      header: true,
      child: Row(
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
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: scheme.secondary,
                fontSize: 11,
                fontVariations: const [FontVariation.weight(700)],
                letterSpacing: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onJoin(BuildContext context) {
    context.read<EventDetailsBloc>().add(JoinEvent());
  }
}

class EventGroupTab extends StatelessWidget {
  final EventDetails details;
  const EventGroupTab({super.key, required this.details});

  @override
  Widget build(BuildContext context) {
    final event = details.event;
    final roster = EventParticipationsPreview(
      event: event,
      previewParticipants: details.previewParticipants,
      previewParticipantsCount: details.previewParticipantsCount,
      onTap: () => context.router.push(
        EventParticipationsRoute(
          eventDetails: details,
          participationPreview: details.previewParticipants,
          eventDetailsBloc: context.read<EventDetailsBloc>(),
        ),
      ),
    );
    final caller = details.callerParticipation;
    if (caller == null ||
        event.status == EventStatusState.canceled ||
        event.status == EventStatusState.finished) {
      return EventDetailsTabScrollWrapper(
        scrollViewKey: 'group_${event.id}',
        child: Padding(
          padding: const EdgeInsets.all(RideSpacing.inset),
          child: roster,
        ),
      );
    }
    return RideGroupScreen(
      api: RideGroupApi(context.read<DioClient>(), event.id),
      people: context.read<UserPositionsBloc>(),
      self: caller.userId,
      roster: roster,
    );
  }
}
