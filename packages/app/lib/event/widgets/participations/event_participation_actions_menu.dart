/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../types/participation/event_participation.dart';
import '../../types/participation/event_role.dart';

enum EventParticipationAction { promote, demote, remove }

class EventParticipationActionsMenu extends StatelessWidget {
  final String eventName;
  final EventParticipation participation;
  final VoidCallback onPromote;
  final VoidCallback onDemote;
  final VoidCallback onRemove;
  final bool canEdit;

  const EventParticipationActionsMenu({
    super.key,
    required this.eventName,
    required this.participation,
    required this.onPromote,
    required this.onDemote,
    required this.onRemove,
    required this.canEdit,
  });

  @override
  Widget build(BuildContext context) {
    if (!canEdit) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return GlassPopupMenuButton<EventParticipationAction>(
      tooltip: 'Actions participant',
      icon: const GlassPopupMenuTriggerIcon(
        iconSize: 18,
        padding: EdgeInsets.all(6),
      ),
      itemBuilder: (_) => [
        if (participation.role == EventRole.organizer)
          glassPopupMenuItem(
            value: EventParticipationAction.demote,
            icon: Icons.manage_accounts_outlined,
            label: 'Retirer les droits d’organisation',
          )
        else
          glassPopupMenuItem(
            value: EventParticipationAction.promote,
            icon: Icons.manage_accounts_outlined,
            label: 'Nommer organisateur de la sortie',
            color: scheme.secondary,
          ),
        glassPopupMenuItem(
          value: EventParticipationAction.remove,
          icon: Icons.person_remove_alt_1_rounded,
          label: 'Retirer de la sortie',
          color: scheme.error,
        ),
      ],
      onSelected: (action) => _confirm(context, action),
    );
  }

  Future<void> _confirm(
    BuildContext context,
    EventParticipationAction action,
  ) async {
    final name = participation.user.username;
    final (title, effect, label, apply) = switch (action) {
      EventParticipationAction.promote => (
        'Donner les droits ?',
        '$name deviendra organisateur de la sortie et pourra la modifier, '
            'gérer les inscriptions et nommer d’autres organisateurs.',
        'Nommer',
        onPromote,
      ),
      EventParticipationAction.demote => (
        'Retirer les droits ?',
        '$name restera dans le groupe et perdra les droits de modification '
            'de la sortie et de gestion des participants.',
        'Retirer les droits',
        onDemote,
      ),
      EventParticipationAction.remove => (
        'Retirer de la sortie ?',
        '$name recevra une notification et perdra sa place et son rôle sur la route.',
        'Désinscrire',
        onRemove,
      ),
    };

    final theme = Theme.of(context);
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: title,
      confirmLabel: label,
      destructiveConfirm: action != EventParticipationAction.promote,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Text(eventName, style: theme.textTheme.titleMedium),
          Text(effect),
          if (action == EventParticipationAction.remove &&
              participation.role == EventRole.organizer)
            Text(
              'En cas de réinscription, $name retrouvera ses droits d’organisation. '
              'Pour éviter cela, retirez les droits avant de désinscrire cette personne.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            )
          else if (action != EventParticipationAction.remove)
            Text(
              'Les rôles de route « Ouvreur » et « Serre-file » restent inchangés.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) apply();
  }
}
