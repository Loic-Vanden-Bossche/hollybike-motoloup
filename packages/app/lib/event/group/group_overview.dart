import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/theme/widgets/ride_trail.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

import '../types/event_details.dart';
import '../types/event_status_state.dart';
import '../types/event_summary.dart';
import '../widgets/event_loading_profile_picture.dart';

class GroupShortcut {
  final IconData icon;
  final String label;
  final VoidCallback open;
  const GroupShortcut(this.icon, this.label, this.open);
}

/// Same destinations, whether the rider is on the road or revisiting a ride.
class GroupShortcuts extends StatelessWidget {
  final List<GroupShortcut> items;
  const GroupShortcuts(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.onPrimary.withValues(alpha: .09)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final unit = MediaQuery.textScalerOf(context).scale(90);
          final horizontal =
              items.length > 1 && box.maxWidth >= unit * items.length;
          final style = TextStyle(
            fontSize: 13,
            color: colors.onPrimary,
            fontWeight: FontWeight.w600,
          );
          Widget label(GroupShortcut item) => ContentReveal(
            revision: item.label,
            child: Text(
              item.label,
              style: style,
              textAlign: horizontal ? TextAlign.center : TextAlign.start,
            ),
          );
          final tiles = [
            for (final item in items)
              Semantics(
                button: true,
                child: InkWell(
                  onTap: item.open,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontal ? 4 : 16,
                      vertical: 13,
                    ),
                    child: horizontal
                        ? Column(
                            spacing: 5,
                            children: [
                              Icon(item.icon, color: colors.secondary),
                              label(item),
                            ],
                          )
                        : Row(
                            spacing: 12,
                            children: [
                              Icon(item.icon, color: colors.secondary),
                              Expanded(child: label(item)),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: colors.secondary,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
          ];
          if (!horizontal) {
            return Column(
              children: [
                for (final (index, tile) in tiles.indexed) ...[
                  if (index != 0)
                    const Divider(height: 1, indent: 52, endIndent: 16),
                  tile,
                ],
              ],
            );
          }
          return Row(
            children: [
              for (final (index, tile) in tiles.indexed) ...[
                if (index != 0)
                  Container(
                    width: 1,
                    height: 32,
                    color: colors.onPrimary.withValues(alpha: .12),
                  ),
                Expanded(child: tile),
              ],
            ],
          );
        },
      ),
    );
  }
}

class GroupOverview extends StatelessWidget {
  final EventDetails details;
  final EventSummary? report;
  final VoidCallback onOwner;
  final VoidCallback? onJoin, onRetry;
  final List<GroupShortcut> shortcuts;

  const GroupOverview({
    super.key,
    required this.details,
    required this.onOwner,
    required this.shortcuts,
    this.onRetry,
    this.onJoin,
    this.report,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final owner = details.event.owner;
    final status = details.event.status;
    final (icon, phase) = switch (status) {
      EventStatusState.finished => (Icons.flag_rounded, 'Sortie terminée'),
      EventStatusState.canceled => (
        Icons.event_busy_outlined,
        'Sortie annulée',
      ),
      EventStatusState.now => (Icons.sensors_rounded, 'En route'),
      EventStatusState.pending => (
        Icons.edit_calendar_outlined,
        'En préparation',
      ),
      EventStatusState.scheduled => (
        Icons.event_available_outlined,
        'Sortie à venir',
      ),
    };
    final count = report?.participants ?? details.previewParticipantsCount;
    final title = switch (count) {
      0 => 'Aucun participant',
      1 => '1 participant',
      _ => '$count participants',
    };
    final distance = report?.recordedDistance;
    final riders = report?.completedRiders ?? 0;
    final note = switch (status) {
      EventStatusState.canceled => 'Les inscriptions sont fermées.',
      EventStatusState.pending => 'La sortie n’est pas encore publiée.',
      EventStatusState.now =>
        'Le suivi du groupe est réservé aux participants.',
      _ => null,
    };
    final body = TextStyle(
      color: c.onPrimaryContainer,
      fontSize: 13,
      height: 1.4,
    );
    final accent = status == EventStatusState.canceled
        ? c.tertiary
        : c.secondary;
    final compact =
        MediaQuery.sizeOf(context).width - 4 * RideSpacing.inset <
        MediaQuery.textScalerOf(context).scale(152);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Row(
          spacing: 6,
          children: [
            Icon(icon, size: 16, color: accent),
            Expanded(
              child: Text(
                phase.toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: accent,
                  fontSize: 11,
                  letterSpacing: 1,
                ),
              ),
            ),
          ],
        ),
        Semantics(
          header: true,
          child: ContentReveal(
            revision: title,
            child: Text(
              title,
              style: TextStyle(
                color: c.onPrimary,
                fontSize: compact ? 17 : 24,
                height: 1.15,
                fontWeight: FontWeight.w800,
                letterSpacing: -.65,
              ),
            ),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RideSpacing.gap,
      children: [
        Material(
          color: c.primaryContainer,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: accent.withValues(alpha: .24)),
          ),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: .12),
                  accent.withValues(alpha: 0),
                ],
              ),
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, box) {
                        final width = MediaQuery.textScalerOf(context)
                            .scale(200);
                        if (box.maxWidth < width + 76) return heading;
                        return Row(
                          children: [
                            Expanded(child: heading),
                            SizedBox(
                              width: (box.maxWidth - width).clamp(76.0, 144.0),
                              child: const AspectRatio(
                                aspectRatio: 2.4,
                                child: RideTrail(),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    if (status == EventStatusState.finished)
                      ContentReveal(
                        ready: riders > 0,
                        resize: true,
                        child: riders > 0
                            ? _rideTotals(riders, distance)
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
                if (note != null) Text(note, style: body),
                if (onRetry != null)
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(child: Text('Bilan indisponible', style: body)),
                      IconButton(
                        tooltip: 'Actualiser la sortie',
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                if (owner.id > 0 && owner.username.trim().isNotEmpty) ...[
                  Divider(height: 1, color: c.onPrimary.withValues(alpha: .1)),
                  Semantics(
                    button: true,
                    child: InkWell(
                      onTap: onOwner,
                      borderRadius: BorderRadius.circular(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          spacing: 12,
                          children: [
                            UserProfilePicture(
                              url: owner.profilePicture,
                              profilePictureKey: owner.profilePictureKey,
                              radius: 19,
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Organisation', style: body),
                                  Text(
                                    owner.username,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: c.onPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: c.secondary,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (onJoin != null)
                  FilledButton.icon(
                    onPressed: onJoin,
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text(
                      'Participer à la sortie',
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (shortcuts.isNotEmpty) GroupShortcuts(shortcuts),
      ],
    );
  }

  Widget _rideTotals(int riders, String? distance) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Wrap(
      spacing: 18,
      runSpacing: 8,
      children: [
        _Fact(Icons.route_rounded, '$riders avec un trajet'),
        if (distance != null)
          _Fact(Icons.two_wheeler_rounded, '$distance cumulés'),
      ],
    ),
  );
}

class _Fact extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Fact(this.icon, this.label);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Icon(icon, color: scheme.secondary, size: 17),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: scheme.onPrimary,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}
