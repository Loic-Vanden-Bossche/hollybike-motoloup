/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/widgets/details/status/event_details_status.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_event.dart';
import 'package:hollybike/shared/utils/dates.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';

class EventFinishedStatus extends StatelessWidget {
  final EventDetails eventDetails;
  final bool isLoading;
  final bool isCurrentEvent;

  int? get currentStepId => eventDetails.currentStepId;

  const EventFinishedStatus({
    super.key,
    required this.eventDetails,
    required this.isLoading,
    this.isCurrentEvent = false,
  });

  @override
  Widget build(BuildContext context) {
    // The summary already shows the end time when there is no action.
    if (!eventDetails.canFinishRecording) return const SizedBox.shrink();
    return EventDetailsStatusBadge(
      status: EventStatusState.finished,
      message:
          'Terminé ${formatPastTime(eventDetails.event.endDate ?? eventDetails.event.startDate.add(const Duration(hours: 4)))}',
      loading: isLoading,
      actionText: 'Terminer mon trajet',
      onAction: _getOnAction(context),
    );
  }

  VoidCallback _getOnAction(BuildContext context) {
    return () async {
      final confirmed = await showGlassConfirmationDialog(
        context: context,
        title: "Terminer mon trajet",
        message: "Êtes-vous sûr de vouloir terminer le parcours ? Vous ne pourrez plus partager votre position en temps réel.",
        cancelLabel: "Annuler",
        confirmLabel: "Terminer",
      );

      if (confirmed == true && context.mounted) {
        if (await finishJournal(
              context,
              eventDetails.event.id,
              currentStepId,
            ) ||
            !context.mounted) {
          return;
        }
        context.read<EventDetailsBloc>().add(
          TerminateUserJourney(stepId: currentStepId),
        );

        if (isCurrentEvent) {
          context.read<MyPositionBloc>().add(DisableSendPositions(eventDetails.event.id));
        }
      }
    };
  }
}
