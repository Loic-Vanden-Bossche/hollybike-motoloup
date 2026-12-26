import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/profile/widgets/journey_outlines.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

import '../debrief/ride_summary.dart';
import '../type/journey_order.dart';
import '../type/user_journey.dart';
import 'journey_thumbnail.dart';
import 'ride_history_tile.dart';
import 'user_journey_modal.dart';

class JourneyHistoryCard extends StatelessWidget {
  final UserJourney journey;
  final MinimalUser user;
  final JourneyOutlines? outlines;
  final JourneyOrder order;
  final ValueChanged<UserJourney>? onSelected;
  final VoidCallback onDeleted;

  const JourneyHistoryCard({
    super.key,
    required this.journey,
    required this.user,
    required this.outlines,
    required this.order,
    required this.onDeleted,
    this.onSelected,
  });

  void _details(BuildContext context) => UserJourneyModal(
    journey: journey,
    user: user,
    isCurrentEvent: false,
    onDeleted: onDeleted,
  ).show(context);

  void _map(BuildContext context, String title) {
    context.router.push(
      UserJourneyMapRoute(
        journeyId: journey.id,
        fileUrl: journey.file,
        eventId: journey.eventId,
        stepId: journey.stepId,
        title: title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final step = journey.stepName?.trim() ?? '';
    final event = journey.eventName?.trim() ?? '';
    final name = journey.name?.trim() ?? '';
    // A linked ride's stored name can be "event x step". Prefer live labels.
    final prefix = '$event x ';
    final title = [
      step,
      if (event.isNotEmpty && name.startsWith(prefix))
        name.substring(prefix.length).trim(),
      event,
      name,
    ].firstWhere((part) => part.isNotEmpty, orElse: () => 'Trajet du club');
    final hasMap = journey.file.trim().isNotEmpty;
    final selected = onSelected;
    final gain = journey.totalElevationGain;
    final summit = journey.maxElevation;
    final peak = summit != null && summit.isFinite
        ? '${rideNumber(summit, decimals: 0)} m'
        : null;
    return RideHistoryTile(
      date: journey.createdAt.toLocal(),
      chronological: order.chronological,
      title: title,
      subtitle: event.isNotEmpty && title != event ? event : null,
      meters: journey.totalDistance,
      seconds: journey.totalTime,
      durationFirst: order == JourneyOrder.duration,
      onTap: () => _details(context),
      preview: hasMap
          ? JourneyThumbnail(
              outlines: outlines,
              id: journey.id,
              title: title,
              onTap: () => _map(context, title),
            )
          : null,
      details: [
        if (gain != null && gain.isFinite && gain >= 0)
          RideStat.ascent(gain, accent: order == JourneyOrder.climb),
        if (peak != null)
          RideStat(
            icon: Icons.terrain_outlined,
            text: 'Max. $peak',
            tooltip: 'Altitude maximale · $peak',
          ),
      ],
      actionLabel: 'Bilan',
      actionTooltip: 'Bilan moto et comparaison',
      action: selected == null
          ? null
          : TextButton.icon(
              onPressed: !hasMap ? null : () => selected(journey),
              icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
              label: const Text('Choisir'),
            ),
    );
  }
}
