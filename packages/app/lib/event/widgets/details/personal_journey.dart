import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/journey/film/film_photos.dart';
import 'package:hollybike/journey/film/film_screen.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/user_journey/widgets/user_journey_modal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';

import '../../types/event_details.dart';
import '../../types/event_status_state.dart';
import '../expenses/personal_balance.dart';
import '../images/show_event_images_picker.dart';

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

  static Future<void> open(
    BuildContext context,
    EventDetails details, {
    bool map = false,
  }) async {
    final caller = details.callerParticipation;
    final journeys = _journeys(details)
        .where((trip) => !map || trip.file.trim().isNotEmpty)
        .toList();
    if (caller == null || journeys.isEmpty) return;
    final session = context.read<AuthBloc?>()?.state.authSession?.key;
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
    if (ride == null ||
        !context.mounted ||
        context.read<AuthBloc?>()?.state.authSession?.key != session) {
      return;
    }
    final step = caller.stepJourneys
        .where((s) => s.journey?.id == ride.id)
        .firstOrNull;
    final stepId = step?.stepId ?? ride.stepId;
    if (map) {
      await context.router.push(
        UserJourneyMapRoute(
          fileUrl: ride.file,
          eventId: details.event.id,
          stepId: stepId,
          journeyId: ride.id,
          title: ride.titleLabel ?? details.event.name,
        ),
      );
      return;
    }
    final balance = PersonalBalance.forEvent(context, details);
    await UserJourneyModal(
      journey: ride,
      personalBalance: balance == null
          ? null
          : RideActions(children: [balance]),
      isCurrentEvent: true,
      stepId: stepId,
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    final caller = details.callerParticipation;
    if (caller == null) return const SizedBox.shrink();
    final balance = PersonalBalance.forEvent(context, details);
    final journeys = _journeys(details);
    final known = journeys.map((j) => j.totalDistance).nonNulls;
    final meters = known.fold(0, (a, b) => a + b);
    final event = details.event.id;
    final finished = details.event.status == EventStatusState.finished;
    final library = context.watch<OfflineLibrary?>();
    final session = context.select((AuthBloc? b) => b?.state.authSession?.key);
    final pending =
        session != null &&
            library != null &&
            !library.closed &&
            library.ready &&
            library.session == session
        ? library.recordings
              .where(
                (log) =>
                    log.pending &&
                    log.event == event &&
                    log.meta['owner'] == caller.userId,
              )
              .toList()
        : const [];
    final partial =
        known.length != journeys.length ||
        pending.isNotEmpty ||
        details.canFinishRecording;
    return Padding(
      padding: EdgeInsets.only(
        top: details.canFinishRecording ? RideSpacing.gap : 0,
        bottom: RideSpacing.gap,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RideActions(
            children: [
              if (pending.isNotEmpty && library != null)
                RideAction(
                  icon: Icons.cloud_upload_outlined,
                  label: pending.contains(library.sending)
                      ? 'Synchronisation en cours'
                      : 'En attente d’envoi',
                  detail: Text(
                    pending.length == 1
                        ? 'Trajet sauvegardé sur ce téléphone'
                        : '${pending.length} trajets sauvegardés sur ce téléphone',
                  ),
                  onTap: () {
                    if (!library.closed &&
                        library.session ==
                            context.read<AuthBloc?>()?.state.authSession?.key) {
                      openOffline(context, library, event);
                    }
                  },
                ),
              if (journeys.isNotEmpty) ...[
                RideAction(
                  icon: Icons.two_wheeler_rounded,
                  label: known.isNotEmpty
                      ? 'Mon bilan moto · ${partial ? '≥ ' : ''}${rideDistance(meters)}'
                      : 'Mon bilan moto',
                  detail: Text(
                    journeys.length == 1
                        ? 'Trajet synchronisé'
                        : '${journeys.length} trajets synchronisés',
                  ),
                  onTap: () => open(context, details),
                ),
                if (journeys.any((trip) => trip.file.trim().isNotEmpty))
                  RideAction(
                    icon: Icons.map_outlined,
                    label: 'Carte de mon trajet',
                    onTap: () => open(context, details, map: true),
                  ),
                RideAction(
                  icon: Icons.auto_stories_outlined,
                  label: 'Mon carnet',
                  detail: const Text('Découvertes et badges de cette sortie'),
                  onTap: () => RiderEntry.open(
                    context,
                    owner: caller.userId,
                    fromEvent: details.event.id,
                  ),
                ),
              ],
              ?balance,
              if (finished) ...[
                RideAction(
                  icon: Icons.add_a_photo_outlined,
                  label: 'Ajouter des photos',
                  onTap: () => showEventImagesPicker(
                    context,
                    event,
                    onUploaded: () {
                      if (context.mounted) refreshFilmAlbum(context, event);
                    },
                  ),
                ),
                RideAction(
                  icon: Icons.movie_creation_outlined,
                  label: 'Film souvenir',
                  onTap: () => RideFilmLink.open(context, event),
                ),
              ],
            ],
          ),
          const SizedBox(height: RideSpacing.gap),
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
