import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/solo/solo_export.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_bloc.dart';
import 'package:hollybike/profile/widgets/profile_journeys.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showGpxExport(
  BuildContext context,
  MinimalUser user,
  SessionKey session,
) async {
  final repository = context.read<UserJourneyRepository>();
  final auth = context.read<AuthBloc>();
  final library = context.read<OfflineLibrary?>();
  final private =
      library != null &&
      library.session == session &&
      await library.bindProfile(user.id);
  if (!context.mounted || auth.state.authSession?.key != session) return;
  var solo = false;
  final journey = await showRideSheet<Object>(
    context: context,
    builder: (sheet) => BlocSelector<AuthBloc, AuthState, bool>(
      selector: (state) => state.authSession?.key == session,
      builder: (context, active) => StatefulBuilder(
        builder: (_, update) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RideSheetHeader(
              title: 'Exporter un GPX',
              subtitle: private
                  ? 'Choisissez un trajet du club ou une balade privée.'
                  : 'Choisissez un trajet du club.',
              icon: Icons.file_download_outlined,
            ),
            if (active && private)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Club')),
                    ButtonSegment(
                      value: true,
                      label: Text('Privé'),
                      icon: Icon(Icons.lock_outline),
                    ),
                  ],
                  selected: {solo},
                  onSelectionChanged: (v) => update(() => solo = v.single),
                ),
              ),
            if (!active)
              const Text('Le compte a changé. Rouvrez l’export.')
            else if (solo && private)
              Flexible(
                child: ListenableBuilder(
                  listenable: library,
                  builder: (_, _) {
                    final rides = library.soloRides
                        .where((r) => r.owner == user.id && r.saved)
                        .toList();
                    if (library.closed ||
                        library.session != session ||
                        library.personalOwner != user.id) {
                      return const Text('Compte indisponible.');
                    }
                    if (rides.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          library.privateSync?.running == true
                              ? 'Restauration en cours…'
                              : 'Aucune balade privée enregistrée sur ce téléphone.',
                        ),
                      );
                    }
                    return ListView.builder(
                      shrinkWrap: true,
                      itemCount: rides.length,
                      itemBuilder: (_, i) {
                        final ride = rides[i];
                        return ListTile(
                          title: Text(ride.name),
                          subtitle: Text(
                            '${DateFormat.yMMMd("fr_FR").format(ride.date)} · ${kilometers(ride.meters)}',
                          ),
                          trailing: const Icon(Icons.download_outlined),
                          onTap: () => Navigator.pop(sheet, ride),
                        );
                      },
                    );
                  },
                ),
              )
            else
              Flexible(
                child: BlocProvider(
                  create: (_) => ProfileJourneysBloc(
                    userJourneyRepository: repository,
                    userId: user.id,
                  ),
                  child: ProfileJourneys(
                    user: user,
                    isMe: true,
                    isNested: false,
                    onJourneySelected: (ride) => Navigator.pop(sheet, ride),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (journey == null ||
      !context.mounted ||
      auth.state.authSession?.key != session) {
    return;
  }
  if (journey is SoloRide && library != null) {
    await exportPersonalGpx(context, library, journey);
    return;
  }
  if (journey is! UserJourney) return;
  final date = DateFormat('yyyy-MM-dd').format(journey.createdAt.toLocal());
  try {
    await repository.downloadUserJourneyFile(
      journey.id,
      'HollyBike-$date-${journey.id}.gpx',
    );
    if (context.mounted && auth.state.authSession?.key == session) {
      Toast.showSuccessToast(context, 'Téléchargement du GPX lancé.');
    }
  } catch (_) {
    if (context.mounted && auth.state.authSession?.key == session) {
      Toast.showErrorToast(context, 'Téléchargement impossible. Réessayez.');
    }
  }
}
