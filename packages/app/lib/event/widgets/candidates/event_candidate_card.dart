/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

import '../../types/participation/event_candidate.dart';
import '../../types/participation/event_role.dart';
import '../event_workspace.dart';
import '../event_loading_profile_picture.dart';

class EventCandidateCard extends StatelessWidget {
  final EventCandidate candidate;
  final bool isSelected;
  final bool alreadyParticipating;
  final void Function() onTap;

  const EventCandidateCard({
    super.key,
    required this.candidate,
    required this.isSelected,
    required this.onTap,
    required this.alreadyParticipating,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      checked: isSelected,
      enabled: !alreadyParticipating,
      child: EventPanel(
        highlighted: isSelected && !alreadyParticipating,
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: alreadyParticipating ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(RideSpacing.gap),
            child: Row(
              spacing: RideSpacing.gap,
              children: [
                UserProfilePicture(
                  url: candidate.profilePicture,
                  profilePictureKey: candidate.profilePictureKey,
                  radius: 21,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(
                        candidate.username,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      if (alreadyParticipating)
                        Text(
                          candidate.eventRole == EventRole.organizer
                              ? 'Déjà organisateur'
                              : 'Déjà inscrit',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  alreadyParticipating
                      ? Icons.lock_outline_rounded
                      : isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: isSelected && !alreadyParticipating
                      ? scheme.secondary
                      : scheme.onPrimaryContainer,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
