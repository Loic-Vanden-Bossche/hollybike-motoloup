/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/event/practice/step_practice.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/offline/library.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/shared/widgets/switch_with_text.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';

import '../../../../positions/bloc/my_position/my_position_bloc.dart';
import '../../../../positions/bloc/my_position/my_position_event.dart';
import '../../../../positions/bloc/my_position/my_position_state.dart';

class EventPositionSwitch extends StatelessWidget {
  final EventDetails eventDetails;
  final MyPositionState state;

  const EventPositionSwitch({
    super.key,
    required this.eventDetails,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final eligible =
        eventDetails.isParticipating &&
        eventDetails.callerParticipation?.journey == null &&
        eventDetails.event.status == EventStatusState.now;
    final current = state.eventId == eventDetails.event.id;
    final failed = current && state.status == MyPositionStatus.error;
    final visible = eligible || state.isRunning || failed;

    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: visible
          ? Padding(
              padding: const EdgeInsets.only(top: RideSpacing.gap),
              child: _switchContent(context, current, failed, eligible),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  Widget _switchContent(
    BuildContext context,
    bool current,
    bool failed,
    bool eligible,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final running = state.isRunning;
    final elsewhere = running && !current;
    final waiting =
        current &&
        running &&
        eventDetails.callerParticipation?.hasRecordedPositions != true;
    final (icon, tone, title, caption) = switch (state) {
      _ when elsewhere => (
        Icons.location_on_outlined,
        scheme.secondary,
        'Partage de position actif',
        'Sur une autre sortie',
      ),
      _ when failed && running => (
        Icons.location_on_outlined,
        scheme.error,
        'Arrêt du partage non confirmé',
        'Réessayez de couper le partage.',
      ),
      _ when failed => (
        Icons.location_off_outlined,
        scheme.error,
        'Suivi GPS indisponible',
        'Vérifiez le GPS, les autorisations et la connexion.',
      ),
      _ when waiting => (
        Icons.gps_not_fixed_rounded,
        scheme.tertiary,
        'Suivi GPS activé',
        'En attente de position…',
      ),
      MyPositionState(isRunning: true) => (
        Icons.gps_fixed_rounded,
        scheme.secondary,
        'Suivi GPS activé',
        'Partage limité à l’échéance indiquée dans Groupe',
      ),
      _ => (
        Icons.location_on_outlined,
        scheme.onPrimaryContainer,
        'Partager ma position',
        'Avec les participants, jusqu’à l’échéance dans Groupe',
      ),
    };

    final leading = CircleAvatar(
      radius: 17,
      backgroundColor: tone.withValues(alpha: .12),
      child: Icon(icon, size: 19, color: tone),
    );
    final subtitle = Text(
      caption,
      style: TextStyle(
        color: failed || waiting ? tone : scheme.onPrimaryContainer,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    );
    if (elsewhere || (!eligible && !running)) {
      return ListTile(
        leading: leading,
        title: Text(
          title,
          style: TextStyle(
            color: scheme.onPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: subtitle,
        tileColor: scheme.primaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      );
    }
    return MergeSemantics(
      child: SwitchWithText(
        alignment: SwitchAlignment.right,
        leading: leading,
        text: title,
        subtitle: subtitle,
        value: running,
        onChange: state is MyPositionLoading
            ? null
            : () => running ? _cancelPositions(context) : _onStart(context),
      ),
    );
  }

  void _onStart(BuildContext context) async {
    final library = context.read<OfflineLibrary?>();
    CycleProfile? cycle;
    if (eventDetails.activity != 'moto') {
      if (library == null) return;
      final key = library.session;
      if (key == null) return;
      cycle = await selectedCycle(
        key,
        eventDetails.activity,
        eventDetails.event.id,
      );
      if (!context.mounted) return;
      cycle ??= await pickEventCycle(
        context,
        key,
        eventDetails.activity,
        eventDetails.event.id,
      );
      if (!context.mounted || cycle == null) return;
    }
    final accepted = await showGlassConfirmationDialog(
      context: context,
      title: 'Partager votre position ?',
      message:
          'HollyBike collecte et envoie votre position précise au serveur '
          'de votre association pour enregistrer votre trajet et le partager '
          'en direct avec les participants de cette sortie, même lorsque '
          'l’application est en arrière-plan ou l’écran éteint. '
          'Le partage s’arrête au plus tard à l’heure autorisée dans Groupe → Fin de la sortie. '
          'L’enregistrement local peut continuer après cette heure. '
          'Le trajet reste sur ce téléphone jusqu’à sa synchronisation. '
          'Vous pouvez arrêter le partage à tout moment.',
      confirmLabel: 'Partager',
    );
    if (accepted == true && context.mounted) {
      context.read<MyPositionBloc>().add(
        EnableSendPosition(
          eventId: eventDetails.event.id,
          eventName: eventDetails.event.name,
          prepare: library == null
              ? null
              : (key) async {
                  if (library.session != key) {
                    throw StateError('Compte modifié');
                  }
                  await library.prepareLive(eventDetails, cycle: cycle);
                },
        ),
      );
    }
  }

  void _cancelPositions(BuildContext context) {
    context.read<MyPositionBloc>().add(
      DisableSendPositions(eventDetails.event.id),
    );
  }
}
