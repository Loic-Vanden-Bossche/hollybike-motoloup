import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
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
  final journey = await showRideSheet<UserJourney>(
    context: context,
    builder: (sheet) => BlocSelector<AuthBloc, AuthState, bool>(
      selector: (state) => state.authSession?.key == session,
      builder: (context, active) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const RideSheetHeader(
            title: 'Exporter un GPX',
            subtitle: 'Choisissez le trajet à télécharger.',
            icon: Icons.file_download_outlined,
          ),
          if (!active)
            const Text('Le compte a changé. Rouvrez l’export.')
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
  );
  if (journey == null ||
      !context.mounted ||
      auth.state.authSession?.key != session) {
    return;
  }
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
