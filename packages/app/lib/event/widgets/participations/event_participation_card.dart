/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_participations_bloc/event_participations_event.dart';
import 'package:hollybike/event/widgets/event_loading_profile_picture.dart';
import 'package:hollybike/event/widgets/participations/event_participation_actions_menu.dart';
import 'package:hollybike/event/widgets/participations/event_participation_modal.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';

import '../../bloc/event_participations_bloc/event_participations_bloc.dart';
import '../../types/participation/event_participation.dart';
import '../../types/participation/event_role.dart';

class EventParticipationCard extends StatelessWidget {
  final int eventId;
  final String eventName;
  final EventParticipation participation;
  final bool isOwner;
  final bool isCurrentUser;
  final bool isCurrentUserOrganizer;

  const EventParticipationCard({
    super.key,
    required this.participation,
    required this.isCurrentUser,
    required this.isCurrentUserOrganizer,
    required this.isOwner,
    required this.eventId,
    required this.eventName,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canEdit = isCurrentUserOrganizer && !isOwner && !isCurrentUser;

    final theme = Theme.of(context);
    final organizer = participation.role == EventRole.organizer;
    return EventPanel(
      padding: EdgeInsets.zero,
      highlighted: isCurrentUser,
      child: InkWell(
        onTap: () => _onOpenParticipationModal(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: RideSpacing.gap,
            vertical: RideSpacing.gap,
          ),
          child: Row(
            children: [
              Hero(
                tag: "user-${participation.user.id}-profile-picture",
                child: UserProfilePicture(
                  url: participation.user.profilePicture,
                  profilePictureKey: participation.user.profilePictureKey,
                  radius: 21,
                ),
              ),
              const SizedBox(width: RideSpacing.gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Hero(
                      tag: "user-${participation.user.id}-username",
                      child: Material(
                        color: Colors.transparent,
                        child: Text(
                          isCurrentUser
                              ? '${participation.user.username} · Moi'
                              : participation.user.username,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ),
                    Text(
                      participation.roleName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: organizer
                            ? scheme.secondary
                            : scheme.onPrimaryContainer,
                        fontWeight: organizer
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: RideSpacing.small),
              EventParticipationActionsMenu(
                // Discard pending actions if a refresh changes this row or its permissions.
                key: ValueKey((
                  eventId,
                  participation.user.id,
                  participation.role,
                  canEdit,
                )),
                eventName: eventName,
                participation: participation,
                canEdit: canEdit,
                onPromote: () => _onPromote(context),
                onDemote: () => _onDemote(context),
                onRemove: () => _onRemove(context),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: scheme.onPrimaryContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onPromote(BuildContext context) {
    context.read<EventParticipationBloc>().add(
      PromoteEventParticipant(userId: participation.user.id),
    );
  }

  void _onDemote(BuildContext context) {
    context.read<EventParticipationBloc>().add(
      DemoteEventParticipant(userId: participation.user.id),
    );
  }

  void _onRemove(BuildContext context) {
    context.read<EventParticipationBloc>().add(
      RemoveEventParticipant(userId: participation.user.id),
    );
  }

  void _onOpenParticipationModal(BuildContext context) {
    final bloc = context.read<EventDetailsBloc?>();
    final sheet = EventParticipationModal(participation: participation);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) =>
          bloc == null ? sheet : BlocProvider.value(value: bloc, child: sheet),
    );
  }
}
