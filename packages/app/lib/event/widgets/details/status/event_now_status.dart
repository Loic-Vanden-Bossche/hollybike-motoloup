/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/journey/screens/ride_mode.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/widgets/details/status/event_details_status.dart';

import '../../../../positions/bloc/my_position/my_position_bloc.dart';
import '../../../../positions/bloc/my_position/my_position_event.dart';
import '../../../bloc/event_details_bloc/event_details_event.dart';
import '../../../types/event_status_state.dart';

import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';

class EventNowStatus extends StatelessWidget {
  final EventDetails eventDetails;
  final bool isLoading;
  final bool isCurrentEvent;

  const EventNowStatus({
    super.key,
    required this.eventDetails,
    this.isLoading = false,
    this.isCurrentEvent = false,
  });

  int? get currentStepId => eventDetails.currentStepId;

  @override
  Widget build(BuildContext context) {
    final ride = RideMap.supported && RideStage.current(eventDetails) != null;
    final finish = _finish(context);
    final badge = EventDetailsStatusBadge(
      loading: isLoading,
      status: EventStatusState.now,
      message: 'L’événement est en cours',
      actionText: ride
          ? (isCurrentEvent ? 'Reprendre Ride' : 'Ouvrir le mode Ride')
          : 'Terminer mon trajet',
      onAction: ride ? () => RideMode.open(context) : finish,
    );
    if (!ride || finish == null) return badge;
    return Column(
      children: [
        badge,
        TextButton.icon(
          icon: const Icon(Icons.flag_outlined),
          label: const Text('Terminer mon trajet'),
          onPressed: isLoading ? null : finish,
        ),
      ],
    );
  }

  VoidCallback? _finish(BuildContext context) {
    if (!eventDetails.canFinishRecording) {
      return null;
    }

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
