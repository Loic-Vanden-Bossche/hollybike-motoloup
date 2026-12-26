/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/app/holly_link.dart';
import 'package:hollybike/app/share_link.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/widgets/details/event_upload_image_modal.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/offline/ride_pause.dart';
import 'package:hollybike/shared/widgets/report_action.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';

import '../../services/event/event_repository.dart';
import '../../bloc/event_details_bloc/event_details_bloc.dart';
import '../../bloc/event_details_bloc/event_details_event.dart';

enum EventDetailsAction {
  share,
  edit,
  leave,
  delete,
  cancel,
  finish,
  uploadImage,
  report,
}

class EventDetailsActionsMenu extends StatelessWidget {
  final int eventId;
  final String eventName;
  final String? tab;
  final int? step;
  final EventStatusState status;
  final bool isOwner;
  final bool isJoined;
  final bool isOrganizer;
  final bool hasImage;
  final VoidCallback onEdit;

  const EventDetailsActionsMenu({
    super.key,
    required this.eventId,
    required this.eventName,
    this.tab,
    this.step,
    required this.status,
    required this.isOwner,
    required this.isJoined,
    required this.isOrganizer,
    required this.hasImage,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final actions = _buildActions(context);

    if (actions.isEmpty) return const SizedBox();

    return GlassPopupMenuButton<EventDetailsAction>(
      tooltip: isOrganizer || isOwner ? 'Organiser' : 'Actions de la sortie',
      padding: const EdgeInsets.all(14),
      icon: Icon(
        Icons.more_vert_rounded,
        size: 20,
        color: Theme.of(context).colorScheme.onPrimary,
      ),
      itemBuilder: (_) => actions,
      onSelected: (value) => _onSelected(context, value),
    );
  }

  List<PopupMenuItem<EventDetailsAction>> _buildActions(BuildContext context) {
    final actions = <PopupMenuItem<EventDetailsAction>>[];

    if (canShareLink(context)) {
      actions.add(
        glassPopupMenuItem(
          value: EventDetailsAction.share,
          icon: Icons.share_outlined,
          label: 'Partager le lien',
        ),
      );
    }

    if (isOrganizer) {
      actions.add(
        glassPopupMenuItem(
          value: EventDetailsAction.edit,
          icon: Icons.edit_rounded,
          label: 'Modifier la sortie',
        ),
      );
    }
    if (isJoined && !isOwner) {
      actions.add(
        glassPopupMenuItem(
          value: EventDetailsAction.leave,
          icon: Icons.exit_to_app,
          label: 'Me désinscrire',
        ),
      );
    }

    if (isOrganizer) {
      actions.add(
        glassPopupMenuItem(
          value: EventDetailsAction.uploadImage,
          icon: Icons.image,
          label: hasImage ? "Modifier l'image" : "Ajouter une image",
        ),
      );
    }

    if (isOrganizer && status == EventStatusState.scheduled) {
      actions.add(
        glassPopupMenuItem(
          value: EventDetailsAction.cancel,
          icon: Icons.cancel,
          label: "Annuler la sortie",
        ),
      );
    }

    if (isOrganizer && status == EventStatusState.now) {
      actions.add(
        glassPopupMenuItem(
          value: EventDetailsAction.finish,
          icon: Icons.flag,
          label: "Clôturer la sortie pour tous",
        ),
      );
    }

    if (isOwner && status != EventStatusState.now) {
      actions.add(
        glassPopupMenuItem(
          value: EventDetailsAction.delete,
          icon: Icons.delete,
          label: "Supprimer la sortie",
        ),
      );
    }

    if (!isOrganizer) {
      actions.add(
        ReportAction.event.menuItem(context, EventDetailsAction.report),
      );
    }

    return actions;
  }

  void _onSelected(BuildContext context, EventDetailsAction value) {
    switch (value) {
      case EventDetailsAction.share:
        shareLink(context, HollyLink.eventUrl(eventId, tab: tab, step: step));
      case EventDetailsAction.edit:
        onEdit();
        break;
      case EventDetailsAction.leave:
        _onLeave(context);
        break;
      case EventDetailsAction.delete:
        _onDelete(context);
        break;
      case EventDetailsAction.cancel:
        _onCancel(context);
        break;
      case EventDetailsAction.finish:
        _onFinish(context);
        break;
      case EventDetailsAction.uploadImage:
        _onUploadImage(context);
      case EventDetailsAction.report:
        ReportAction.event.show(context, eventId, targetLabel: eventName);
    }
  }

  void _onFinish(BuildContext context) async {
    final repository = context.read<EventRepository>();
    final int open;
    try {
      open = (await repository.eventApi.getSummary(eventId)).openRecordings;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Impossible de vérifier les enregistrements. Vérifiez la connexion et réessayez.',
            ),
          ),
        );
      }
      return;
    }
    if (!context.mounted) return;
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: "Clôturer la sortie pour tous",
      message: open > 0
          ? "$open enregistrement(s) encore ouvert(s). Terminer tout de même la sortie ?"
          : "Terminer cette sortie ?",
      cancelLabel: "Annuler",
      confirmLabel: "Terminer",
    );

    if (confirmed == true && context.mounted) {
      context.read<EventDetailsBloc>().add(FinishEvent());
    }
  }

  void _onCancel(BuildContext context) async {
    final count = context
        .read<EventDetailsBloc>()
        .state
        .eventDetails
        ?.previewParticipantsCount;
    if (count == null) return;
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: "Annuler la sortie",
      message: "Annuler cette sortie et prévenir les $count inscrit(s) ?",
      cancelLabel: "Revenir en arrière",
      confirmLabel: "Confirmer",
      destructiveConfirm: true,
    );

    if (confirmed == true && context.mounted) {
      context.read<EventDetailsBloc>().add(CancelEvent());
    }
  }

  void _onDelete(BuildContext context) async {
    if (status == EventStatusState.now) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Impossible de supprimer une sortie en cours."),
        ),
      );
      return;
    }

    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: "Supprimer la sortie",
      message: "Êtes-vous sûr de vouloir supprimer cette sortie ?",
      cancelLabel: "Annuler",
      confirmLabel: "Supprimer",
      destructiveConfirm: true,
    );

    if (confirmed == true && context.mounted) {
      context.read<EventDetailsBloc>().add(DeleteEvent());
    }
  }

  Future<void> _onLeave(BuildContext context) async {
    final bloc = context.read<EventDetailsBloc>();
    final details = bloc.state.eventDetails;
    if (details == null ||
        details.event.id != eventId ||
        !details.isParticipating ||
        details.isOwner ||
        bloc.leaving) {
      return;
    }
    final ride = RidePause.capture(context);
    if (ride.busy) {
      showRideIssue(
        context,
        'Mise à jour du GPS en cours. Réessayez dans un instant.',
      );
      return;
    }
    final sharing = ride.sharing == eventId;
    final local = ride.local?.event == eventId;
    final consequence = sharing
        ? 'Le partage de position s’arrêtera sur ce téléphone, même si la désinscription échoue. Le tracé restera enregistré ici.'
        : local
        ? 'Le GPS de cette sortie sera mis en pause, même si la désinscription échoue. Le tracé restera sur ce téléphone.'
        : ride.active
        ? 'Le suivi de votre autre balade continuera.'
        : '';
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: 'Me désinscrire de « ${details.event.name} » ?',
      message: [
        'Votre place sera libérée. Vous perdrez l’accès aux contenus réservés aux inscrits.',
        if (consequence.isNotEmpty) consequence,
      ].join('\n\n'),
      confirmLabel: 'Me désinscrire',
      cancelLabel: 'Rester inscrit',
      destructiveConfirm: true,
    );
    bool valid() =>
        context.mounted &&
        !bloc.isClosed &&
        !bloc.leaving &&
        ride.current(context) &&
        bloc.state.eventDetails?.callerParticipation?.userId ==
            details.callerParticipation?.userId;
    if (confirmed != true || !context.mounted || !valid()) return;
    final paused = await ride.pause(context, onlyEvent: eventId);
    if (!context.mounted || !valid()) return;
    if (!paused) {
      final status = sharing && ride.gps?.state.isRunning == false
          ? 'Partage arrêté. Sauvegarde GPS non confirmée.'
          : 'État du GPS modifié ou arrêt non confirmé.';
      showRideIssue(context, '$status Désinscription annulée.');
      return;
    }
    bloc.add(LeaveEvent(sharingStopped: sharing, recordingPaused: local));
  }

  void _onUploadImage(BuildContext context) {
    final bloc = context.read<EventDetailsBloc>();
    showPhotoSheet<void>(
      context,
      builder: (_) =>
          BlocProvider.value(value: bloc, child: const EventUploadImageModal()),
    );
  }
}
