/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

import '../debrief/ride_summary.dart';
import 'user_journey_modal.dart';

class UserJourneyContent extends StatelessWidget {
  final UserJourney existingJourney;
  final MinimalUser? user;
  final Color color;
  final bool isCurrentEvent;
  final void Function()? onDeleted;
  final bool showDate;
  final void Function(UserJourney)? onJourneySelected;
  final Color? accentColor;
  final int? eventStepId;
  final String? contextLabel;

  const UserJourneyContent({
    super.key,
    required this.existingJourney,
    this.user,
    this.color = Colors.transparent,
    required this.isCurrentEvent,
    this.onDeleted,
    required this.showDate,
    this.onJourneySelected,
    this.accentColor,
    this.eventStepId,
    this.contextLabel,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: color,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        splashColor: (accentColor ?? scheme.secondary).withValues(alpha: .14),
        highlightColor: scheme.onPrimary.withValues(alpha: .05),
        onTap: onJourneySelected == null ? () => showDetails(context) : null,
        onTapDown: onJourneySelected != null
            ? (details) => showJourneyMenu(context, details)
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: [
                if (showDate)
                  Text(
                    existingJourney.dateLabel,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (onJourneySelected != null)
                  Text('Choisir', style: TextStyle(color: scheme.secondary)),
              ],
            ),
            if (showDate || onJourneySelected != null)
              const SizedBox(height: 8),
            if (contextLabel != null) ...[
              Text(
                contextLabel!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onPrimary.withValues(alpha: 0.78),
                  fontSize: 11.5,
                  fontVariations: const [FontVariation.weight(620)],
                ),
              ),
              const SizedBox(height: 6),
            ],
            Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (existingJourney.totalDistance != null)
                  Text(
                    rideDistance(existingJourney.totalDistance!),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                if (existingJourney.totalTime != null)
                  Text(
                    rideTime(existingJourney.totalTime!),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (existingJourney.totalElevationGain != null)
                  _JourneyMetricPill(
                    icon: Icons.north_east_rounded,
                    label: 'D+',
                    value: '${existingJourney.totalElevationGain!.round()} m',
                  ),
                if (existingJourney.maxElevation != null)
                  _JourneyMetricPill(
                    icon: Icons.terrain_rounded,
                    label: 'Altitude max.',
                    value: '${existingJourney.maxElevation!.round()} m',
                  ),
              ],
            ),
            if (onJourneySelected == null) ...[
              const SizedBox(height: 10),
              Row(
                spacing: 6,
                children: [
                  Icon(
                    Icons.two_wheeler_rounded,
                    size: 18,
                    color: scheme.secondary,
                  ),
                  Expanded(
                    child: Text(
                      'Bilan moto et comparaison',
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: scheme.secondary),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: scheme.secondary,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  void showJourneyMenu(BuildContext context, TapDownDetails details) async {
    final value = await showGlassPopupMenu(
      context: context,
      position: RelativeRect.fromLTRB(
        details.globalPosition.dx,
        details.globalPosition.dy,
        details.globalPosition.dx,
        details.globalPosition.dy,
      ),
      items: [
        glassPopupMenuItem(value: 'select', label: 'Sélectionner ce trajet'),
        glassPopupMenuItem(value: 'details', label: 'Détails du trajet'),
      ],
    );

    if (value == 'select') {
      onJourneySelected?.call(existingJourney);
    } else if (value == 'details' && context.mounted) {
      showDetails(context);
    }
  }

  void showDetails(BuildContext context) => UserJourneyModal(
    journey: existingJourney,
    user: user,
    isCurrentEvent: isCurrentEvent,
    onDeleted: onDeleted,
    stepId: eventStepId,
  ).show(context);
}

class _JourneyMetricPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _JourneyMetricPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: scheme.secondary.withValues(alpha: 0.08),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: scheme.secondary.withValues(alpha: 0.70)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '$label $value',
              style: TextStyle(
                color: scheme.secondary.withValues(alpha: 0.85),
                fontSize: 11,
                fontVariations: const [FontVariation.weight(600)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
