/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/widgets/event_loading_profile_picture.dart';

import '../../types/participation/event_participation.dart';

class EventParticipationsPreview extends StatelessWidget {
  final Event event;
  final List<EventParticipation> previewParticipants;
  final int previewParticipantsCount;
  final void Function() onTap;

  final _avatarSize = 36.0;

  const EventParticipationsPreview({
    super.key,
    required this.event,
    required this.previewParticipants,
    required this.previewParticipantsCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.primaryContainer.withValues(alpha: .96),
                  scheme.primaryContainer.withValues(alpha: .86),
                ],
              ),
              border: Border.all(
                color: scheme.onPrimary.withValues(alpha: 0.12),
                width: 1,
              ),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: RideSpacing.inset,
              vertical: RideSpacing.gap,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Reserve a line for the count and chevron before fitting faces.
                final countWidth =
                    MediaQuery.textScalerOf(context).scale(12) * 8;
                final available = constraints.maxWidth - countWidth - 28;
                final faces = (available / (_avatarSize / 2)).floor() - 1;
                return Row(
                  children: [
                    EventParticipantAvatars(
                      participants: previewParticipants,
                      faces: faces.clamp(1, 4),
                      size: _avatarSize,
                    ),
                    const SizedBox(width: RideSpacing.small),
                    Expanded(child: _buildCountText(scheme)),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.secondary,
                      size: 16,
                    ),
                  ],
                );
              },
            ),
          ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(22),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountText(ColorScheme scheme) {
    final style = TextStyle(
      color: scheme.onPrimary.withValues(alpha: 0.88),
      fontSize: 12,
      fontVariations: const [FontVariation.weight(650)],
    );

    if (previewParticipantsCount == 0) {
      return Text(
        'Aucun participant',
        style: style.copyWith(
          color: scheme.onPrimaryContainer,
          fontVariations: const [FontVariation.weight(500)],
        ),
      );
    }

    if (previewParticipantsCount == 1) {
      return Text('1 participant', style: style);
    }

    return Text('$previewParticipantsCount participants', style: style);
  }
}

class EventParticipantAvatars extends StatelessWidget {
  const EventParticipantAvatars({
    super.key,
    required this.participants,
    required this.faces,
    required this.size,
  });
  final List<EventParticipation> participants;
  final int faces;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (participants.isEmpty) {
      return Icon(
        Icons.people_alt_rounded,
        color: scheme.onPrimary.withValues(alpha: 0.40),
        size: 22,
      );
    }

    final shown = participants.take(faces).toList();
    final avatarRadius = size / 2;

    return SizedBox(
      height: size,
      width: (shown.length * avatarRadius) + avatarRadius,
      child: Stack(
        alignment: Alignment.topLeft,
        children: shown.asMap().entries.map((entry) {
          final participation = entry.value;
          final index = entry.key;

          final avatar = Hero(
            tag: "user-${participation.user.id}-profile-picture",
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: scheme.primaryContainer,
                  width: size / 12,
                ),
              ),
              child: UserProfilePicture(
                url: participation.user.profilePicture,
                profilePictureKey: participation.user.profilePictureKey,
                radius: avatarRadius,
              ),
            ),
          );

          if (index == 0) return avatar;

          return Positioned(
            top: 0,
            left: avatarRadius * index.toDouble(),
            child: avatar,
          );
        }).toList(),
      ),
    );
  }
}
