/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';

class EventJoinButton extends StatelessWidget {
  final bool isJoined;
  final bool canJoin;
  final void Function(BuildContext context) onJoin;

  const EventJoinButton({
    super.key,
    required this.isJoined,
    required this.canJoin,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    if (isJoined) return _buildJoinedBadge(context);
    if (!canJoin) return const SizedBox.shrink();
    return _buildJoinButton(context);
  }

  Widget _buildJoinedBadge(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ClipRRect(
      borderRadius: BorderRadius.circular(50),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: RideSpacing.inset,
          vertical: RideSpacing.gap,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(50),
          color: scheme.secondary.withValues(alpha: 0.14),
          border: Border.all(
            color: scheme.secondary.withValues(alpha: 0.28),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, color: scheme.secondary, size: 14),
            const SizedBox(width: RideSpacing.small),
            Text(
              'Inscrit',
              style: TextStyle(
                color: scheme.secondary,
                fontSize: 12,
                fontVariations: const [FontVariation.weight(700)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJoinButton(BuildContext context) => FilledButton(
    onPressed: () => onJoin(context),
    child: Text(
      ClubScope.customOf(context)?.roadbook == true
          ? 'Je participe'
          : 'Rejoindre',
    ),
  );
}
