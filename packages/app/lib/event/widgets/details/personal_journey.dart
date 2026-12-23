import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/user_journey/widgets/user_journey_modal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';

import '../../types/event_details.dart';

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
    final ride = journeys.length == 1
        ? journeys.single
        : await showModalBottomSheet<UserJourney>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            builder: (context) => SafeArea(
              top: false,
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Choisir une étape',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  for (final (i, trip) in journeys.indexed)
                    ListTile(
                      leading: const Icon(Icons.two_wheeler_rounded),
                      title: Text(
                        trip.stepName ?? trip.titleLabel ?? 'Étape ${i + 1}',
                      ),
                      subtitle: Text(
                        [
                          trip.distanceLabel,
                          trip.totalTimeLabel,
                        ].where((s) => s.isNotEmpty).join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.pop(context, trip),
                    ),
                ],
              ),
            ),
          );
    if (ride == null || !context.mounted) return;
    final step = caller.stepJourneys
        .where((s) => s.journey?.id == ride.id)
        .firstOrNull;
    await UserJourneyModal(
      journey: ride,
      isCurrentEvent: true,
      stepId: step?.stepId ?? ride.stepId,
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    final caller = details.callerParticipation!;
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
          if (journeys.isNotEmpty) ...[
            RideActions(
              children: [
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
