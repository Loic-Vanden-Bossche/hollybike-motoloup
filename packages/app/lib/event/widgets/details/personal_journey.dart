import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/user_journey/widgets/user_journey_modal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';

import '../../types/event_details.dart';
import '../expenses/personal_balance.dart';

class PersonalJourney extends StatelessWidget {
  final EventDetails details;
  final VoidCallback onPhotos;
  const PersonalJourney({
    super.key,
    required this.details,
    required this.onPhotos,
  });

  static List<UserJourney> _journeys(EventDetails details) {
    final caller = details.callerParticipation;
    if (caller == null) return const [];
    final journeys = caller.stepJourneys
        .map((s) => s.journey)
        .nonNulls
        .toList();
    if (journeys.isEmpty && caller.journey != null) {
      journeys.add(caller.journey!);
    }
    return journeys;
  }

  static bool available(EventDetails details) => _journeys(details).isNotEmpty;

  static Future<void> open(BuildContext context, EventDetails details) async {
    final caller = details.callerParticipation;
    final journeys = _journeys(details);
    if (caller == null || journeys.isEmpty) return;
    final balance = PersonalBalance.forEvent(context, details);
    final ride = journeys.length == 1
        ? journeys.single
        : await showRideSheet<UserJourney>(
            context: context,
            builder: (context) => ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                const RideSheetHeader(
                  title: 'Choisir une étape',
                  icon: Icons.route_rounded,
                ),
                for (final (i, trip) in journeys.indexed)
                  RideSheetOption(
                    icon: Icons.two_wheeler_rounded,
                    title: trip.stepName ?? trip.titleLabel ?? 'Étape ${i + 1}',
                    subtitle:
                        trip.totalDistance == null && trip.totalTime == null
                        ? null
                        : [
                            trip.distanceLabel,
                            trip.totalTimeLabel,
                          ].where((s) => s.isNotEmpty).join(' · '),
                    onTap: () => Navigator.pop(context, trip),
                  ),
              ],
            ),
          );
    if (ride == null || !context.mounted) return;
    final step = caller.stepJourneys
        .where((s) => s.journey?.id == ride.id)
        .firstOrNull;
    await UserJourneyModal(
      journey: ride,
      personalBalance: balance == null
          ? null
          : RideActions(children: [balance]),
      isCurrentEvent: true,
      stepId: step?.stepId ?? ride.stepId,
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    final caller = details.callerParticipation;
    if (caller == null) return const SizedBox.shrink();
    final balance = PersonalBalance.forEvent(context, details);
    final journeys = _journeys(details);
    final meters = journeys.fold(0, (a, b) => a + (b.totalDistance ?? 0));
    return Padding(
      padding: EdgeInsets.only(
        top: details.canFinishRecording ? RideSpacing.gap : 0,
        bottom: RideSpacing.gap,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (journeys.isNotEmpty || balance != null) ...[
            RideActions(
              children: [
                if (journeys.isNotEmpty) ...[
                  RideAction(
                    icon: Icons.two_wheeler_rounded,
                    label: meters > 0
                        ? 'Mon bilan moto · ${rideDistance(meters)}'
                        : 'Mon bilan moto',
                    detail: const Text(
                      'Statistiques et comparaison avec le groupe',
                    ),
                    onTap: () => open(context, details),
                  ),
                  RideAction(
                    icon: Icons.auto_stories_outlined,
                    label: 'Mon carnet',
                    detail: const Text('Revoir le tracé et associer une moto'),
                    onTap: () => RiderEntry.open(
                      context,
                      owner: caller.userId,
                      fromEvent: details.event.id,
                    ),
                  ),
                ],
                ?balance,
              ],
            ),
            const SizedBox(height: RideSpacing.gap),
          ],
          FilledButton.icon(
            icon: const Icon(Icons.photo_library_outlined),
            onPressed: onPhotos,
            label: const Text(
              'Retrouver les souvenirs',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
