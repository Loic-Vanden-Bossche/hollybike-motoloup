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
import 'package:hollybike/shared/utils/dates.dart';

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

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _onOpenParticipationModal(context),
        child: Ink(
          padding: const EdgeInsets.symmetric(
            horizontal: RideSpacing.inset,
            vertical: RideSpacing.gap,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: isCurrentUser
                ? scheme.secondary.withValues(alpha: 0.12)
                : scheme.onPrimary.withValues(alpha: 0.05),
            border: Border.all(
              color: isCurrentUser
                  ? scheme.secondary.withValues(alpha: 0.34)
                  : scheme.onPrimary.withValues(alpha: 0.12),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Hero(
                tag: "user-${participation.user.id}-profile-picture",
                child: UserProfilePicture(
                  url: participation.user.profilePicture,
                  profilePictureKey: participation.user.profilePictureKey,
                  radius: 22,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Hero(
                      tag: "user-${participation.user.id}-username",
                      child: Material(
                        color: Colors.transparent,
                        child: Text(
                          participation.user.username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: scheme.onPrimary,
                                fontVariations: const [
                                  FontVariation.weight(740),
                                ],
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    _buildRoleBadge(context),
                    const SizedBox(height: 3),
                    Text(
                      'Inscrit ${formatPastTime(participation.joinedDateTime)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimary.withValues(alpha: 0.62),
                      ),
                    ),
                    if (isCurrentUser) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Vous participez à cette sortie',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.secondary,
                          fontVariations: const [FontVariation.weight(650)],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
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
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: scheme.onPrimary.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoleBadge(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isOrganizerRole = participation.role == EventRole.organizer;
    final color = isOrganizerRole ? scheme.secondary : scheme.onPrimary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: color.withValues(alpha: isOrganizerRole ? 0.18 : 0.1),
        border: Border.all(
          color: color.withValues(alpha: isOrganizerRole ? 0.36 : 0.2),
          width: 1,
        ),
      ),
      child: Text(
        participation.roleName,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color.withValues(alpha: 0.95),
          fontVariations: const [FontVariation.weight(700)],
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
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) {
        return BlocProvider.value(
          value: context.read<EventDetailsBloc>(),
          child: EventParticipationModal(participation: participation),
        );
      },
    );
  }
}
