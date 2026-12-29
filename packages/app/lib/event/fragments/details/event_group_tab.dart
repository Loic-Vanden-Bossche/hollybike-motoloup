import '../../widgets/expenses/repayments.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/journey/film/film_screen.dart';
import 'package:hollybike/journey/screens/ride_mode.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/widgets/loaders/themed_refresh_indicator.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:material_ui/material_ui.dart';

import '../../bloc/event_details_bloc/event_details_bloc.dart';
import '../../group/group_directory.dart';
import '../../group/group_overview.dart';
import '../../group/ride_group.dart';
import '../../group/ride_group_screen.dart';
import '../../types/event_details.dart';
import '../../types/event_status_state.dart';
import '../../types/event_summary.dart';
import '../../types/participation/event_participation.dart';
import '../../waitlist/registration.dart';
import '../../widgets/details/event_details_scroll_wrapper.dart';
import '../../widgets/details/event_summary_card.dart';
import '../../widgets/details/personal_journey.dart';
import '../../widgets/details/status/confirm_publication.dart';
import '../../widgets/details/status/event_finished_status.dart';
import '../../widgets/expenses/expenses_preview_card.dart';
import '../../widgets/participations/event_participation_modal.dart';

class EventGroupTab extends StatelessWidget {
  final EventDetails details;
  final EventSummaryRequest? summary;
  final bool active;
  final Future<void> Function() onRefreshEvent;
  final ValueChanged<int> onMap;
  final VoidCallback onPhotos;

  const EventGroupTab({
    super.key,
    required this.details,
    required this.active,
    required this.onRefreshEvent,
    required this.onMap,
    required this.onPhotos,
    this.summary,
  });

  void _all(BuildContext context) => context.router.push(
    EventParticipationsRoute(
      eventDetails: details,
      participationPreview: details.previewParticipants,
      eventDetailsBloc: context.read<EventDetailsBloc>(),
    ),
  );

  void _member(BuildContext context, EventParticipation participant) {
    final bloc = context.read<EventDetailsBloc>();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: EventParticipationModal(participation: participant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final event = details.event;
    final caller = details.callerParticipation;
    final finished = event.status == EventStatusState.finished;
    final cancelled = event.status == EventStatusState.canceled;
    final steps = details.journeySteps;
    final step =
        steps.where((s) => s.id == details.currentStepId).firstOrNull ??
        steps.where((s) => s.isCurrent).firstOrNull ??
        steps.firstOrNull;
    final route = step == null || cancelled
        ? null
        : GroupShortcut(Icons.map_outlined, 'Carte', () => onMap(step.id));

    // Only a registered, active ride may create the shared position listener.
    if (caller != null && !finished && !cancelled) {
      return RideGroupScreen(
        key: ValueKey((event.id, caller.userId, event.status)),
        active: active,
        onRefreshEvent: onRefreshEvent,
        api: RideGroupApi(context.read<DioClient>(), event.id),
        people: context.read<UserPositionsBloc>(),
        self: caller.userId,
        roster: GroupShortcuts([
          GroupShortcut(Icons.groups_outlined, 'Inscrits', () => _all(context)),
          if (event.status == EventStatusState.scheduled ||
              event.status == EventStatusState.pending && details.isOrganizer)
            GroupShortcut(
              Icons.event_seat_outlined,
              'Places',
              () => RideRegistration.open(context, event.id),
            ),
          ?route,
          GroupShortcut(
            Icons.payments_outlined,
            'Mes remboursements',
            () => openRepayments(context, event.id),
          ),
          if (RideMap.supported && RideStage.current(details) != null)
            GroupShortcut(
              Icons.navigation_outlined,
              'Mode Ride',
              () => RideMode.open(context),
            ),
        ]),
      );
    }

    final compact =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(220);
    final personal = [
      if (cancelled && details.isOrganizer)
        RideAction(
          icon: Icons.event_repeat_rounded,
          label: 'Republier la sortie',
          onTap: () => confirmPublication(context),
        ),
      if (finished && PersonalJourney.available(details))
        RideAction(
          icon: Icons.two_wheeler_rounded,
          label: 'Mon bilan moto',
          detail: const Text('Comparer mon trajet avec le groupe'),
          onTap: () => PersonalJourney.open(context, details),
        ),
      if ((finished || cancelled) &&
          (caller != null ||
              details.expenses != null && details.totalExpense != null))
        RideAction(
          icon: Icons.receipt_long_outlined,
          label: details.expenses != null
              ? 'Dépenses du groupe'
              : compact
              ? 'Mes frais'
              : 'Mes remboursements',
          onTap: () => ExpensesPreviewCard.open(context, event.id),
        ),
    ];
    return ThemedRefreshIndicator(
      onRefresh: onRefreshEvent,
      child: EventDetailsTabScrollWrapper(
        scrollViewKey:
            'group_${event.id}_${event.status.name}_${caller?.userId}',
        child: Padding(
          padding: EventDetailsTabScrollWrapper.contentPadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RideSpacing.gap,
            children: [
              FutureBuilder<EventSummary>(
                key: ObjectKey(summary),
                future: finished && active ? summary?.read() : null,
                builder: (context, snapshot) {
                  final report = snapshot.data;
                  return GroupOverview(
                    details: details,
                    report: report,
                    onRetry: snapshot.hasError ? onRefreshEvent : null,
                    onOwner: () => context.router.push(
                      ProfileRoute(urlId: '${event.owner.id}'),
                    ),
                    onJoin: details.canJoin
                        ? () => RideRegistration.open(context, event.id)
                        : null,
                    shortcuts: [
                      if (finished)
                        GroupShortcut(
                          Icons.photo_library_outlined,
                          report != null && report.photos > 0
                              ? report.gallery
                              : 'Souvenirs',
                          onPhotos,
                        ),
                      if (finished && caller != null)
                        GroupShortcut(
                          Icons.movie_creation_outlined,
                          'Film souvenir',
                          () => RideFilmLink.open(context, event.id),
                        ),
                      ?route,
                    ],
                  );
                },
              ),
              if (finished && details.canFinishRecording)
                BlocBuilder<MyPositionBloc, MyPositionState>(
                  builder: (context, state) => EventFinishedStatus(
                    eventDetails: details,
                    isLoading: state is MyPositionLoading,
                    isCurrentEvent:
                        state.isRunning && state.eventId == event.id,
                  ),
                ),
              if (personal.isNotEmpty) RideActions(children: personal),
              GroupDirectory(
                details: details,
                onAll: () => _all(context),
                onMember: (person) => _member(context, person),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
