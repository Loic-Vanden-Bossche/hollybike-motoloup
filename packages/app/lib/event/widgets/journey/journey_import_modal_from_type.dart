/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_bloc.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/widgets/journey/journey_import_review.dart';
import 'package:hollybike/event/widgets/journey/upload_journey_menu.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/event/widgets/journey/upload_journey_modal.dart';
import 'package:hollybike/journey/widgets/journey_tools_modal.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_bloc.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/widgets/user_journey_list_modal.dart';

import '../../../journey/bloc/journeys_library_bloc/journeys_library_bloc.dart';
import '../../../journey/roadbook/roadbook_screen.dart';
import '../../../journey/service/journey_repository.dart';
import '../../../journey/utils/get_journey_file_and_upload_to_event.dart';
import '../../../journey/widgets/journey_library_modal.dart';
import '../../../shared/utils/one_shot_guard.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../bloc/event_journey_bloc/event_journey_event.dart';

import 'package:http/http.dart' as http;

import 'package:path/path.dart' as path;

void journeyImportModalFromType(
  BuildContext context,
  NewJourneyType type,
  Event event, {
  void Function()? selected,
}) async {
  final auth = context.read<AuthBloc>();
  final sessionAtStart = auth.state.authSession?.key;

  Future<File> downloadFile(String url) async {
    final response = await http.get(Uri.parse(url));

    if (response.statusCode != 200) {
      throw const HttpException('Téléchargement impossible');
    }
    final tempDir = Directory.systemTemp;
    final filePath = path.join(
      tempDir.path,
      'temp-import-user-journey.geojson',
    );
    final file = File(filePath);
    await file.writeAsBytes(response.bodyBytes);

    return file;
  }

  Future<void> uploadJourneyFile(File file) async {
    if (!context.mounted || auth.state.authSession?.key != sessionAtStart) {
      return;
    }
    final bloc = context.read<EventJourneyBloc>();
    final imported = await showDialog<bool>(
      barrierDismissible: false,
      context: context,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: UploadJourneyModal(
          request: UploadJourneyFileToEvent(
            eventId: event.id,
            name: event.name,
            stepName: null,
            file: file,
          ),
        ),
      ),
    );
    if (imported == true && context.mounted) {
      Toast.showSuccessToast(context, 'Parcours ajouté à la sortie');
      selected?.call();
    }
  }

  Future<void> preview(File file) async {
    if (!context.mounted || auth.state.authSession?.key != sessionAtStart) {
      return;
    }
    final reviewed = await showRideSheet<File>(
      context: context,
      builder: (_) => JourneyImportReview(initial: file, eventName: event.name),
    );
    if (reviewed != null) await uploadJourneyFile(reviewed);
  }

  switch (type) {
    case NewJourneyType.generator:
    case NewJourneyType.roadbook:
      final added = await RoadbookScreen.edit(
        context,
        event,
        generate: type == NewJourneyType.generator,
      );
      if (added == true && context.mounted) {
        Toast.showSuccessToast(context, 'Roadbook ajouté à la sortie');
        selected?.call();
      }
      break;
    case NewJourneyType.library:
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) {
          return BlocProvider.value(
            value: BlocProvider.of<EventJourneyBloc>(context),
            child: BlocProvider<JourneysLibraryBloc>(
              create: (context) => JourneysLibraryBloc(
                journeyRepository: RepositoryProvider.of<JourneyRepository>(
                  context,
                ),
              ),
              child: JourneyLibraryModal(
                event: event,
                onJourneyAdded: () {
                  selected?.call();
                },
              ),
            ),
          );
        },
      );
      break;
    case NewJourneyType.userJourney:
      final profileBloc = BlocProvider.of<ProfileBloc>(context);

      final currentProfileEvent = profileBloc.currentProfile;

      final currentProfile = currentProfileEvent is ProfileLoadSuccessEvent
          ? currentProfileEvent.profile
          : null;

      final session = profileBloc.state.currentSession?.key;
      if (currentProfile == null ||
          session == null ||
          auth.state.authSession?.key != session) {
        return;
      }

      showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) {
          return BlocProvider<ProfileJourneysBloc>(
            create: (context) => ProfileJourneysBloc(
              userJourneyRepository:
                  RepositoryProvider.of<UserJourneyRepository>(context),
              userId: currentProfile.id,
            ),
            child: UserJourneyListModal(
              session: session,
              fileSelected: (url) async {
                try {
                  final file = await downloadFile(url);
                  if (auth.state.authSession?.key != session) return;
                  await uploadJourneyFile(file);
                } catch (_) {
                  if (context.mounted) {
                    Toast.showErrorToast(
                      context,
                      'Téléchargement impossible. Réessayez.',
                    );
                  }
                }
              },
              user: currentProfile.toMinimalUser(),
            ),
          );
        },
      );
      break;
    case NewJourneyType.file:
      try {
        final file = await getJourneyFile();
        if (file != null) await preview(file);
      } catch (_) {
        if (context.mounted) {
          Toast.showErrorToast(context, 'Fichier inaccessible. Réessayez.');
        }
      }
      break;
    case NewJourneyType.external:
      final externalUploadGuard = OneShotGuard();

      showModalBottomSheet(
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        context: context,
        builder: (context) {
          return JourneyToolsModal(
            onGpxDownloaded: (file) async {
              await handleExternalGpxDownloadedOnce(
                guard: externalUploadGuard,
                file: file,
                uploadJourneyFile: preview,
              );
            },
          );
        },
      );

      break;
  }
}

Future<bool> handleExternalGpxDownloadedOnce({
  required OneShotGuard guard,
  required File file,
  required Future<void> Function(File file) uploadJourneyFile,
  void Function()? onSelected,
}) async {
  if (!guard.consume()) {
    return false;
  }

  await uploadJourneyFile(file);
  onSelected?.call();
  return true;
}
