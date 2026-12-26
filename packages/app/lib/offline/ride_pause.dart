import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

import 'library.dart';
import 'recording.dart';

/// Snapshot what the user actually saw. A dialog can outlive a session, a
/// recording or a change in GPS state, even for the same event.
class RidePause {
  final OfflineLibrary? library;
  final MyPositionBloc? gps;
  final SessionKey? session;
  final Recording? local;
  final int? sharing;
  final MyPositionState? _state;

  RidePause._(this.library, this.gps, this.session)
    : local = library?.active,
      _state = gps?.state,
      sharing = gps?.state.isRunning == true ? gps?.state.eventId : null;

  factory RidePause.capture(BuildContext context) => RidePause._(
    context.read<OfflineLibrary?>(),
    context.read<MyPositionBloc?>(),
    context.read<AuthBloc?>()?.state.authSession?.key,
  );

  bool get active => local != null || sharing != null;
  bool get busy =>
      library?.starting == true ||
      gps?.state is MyPositionInitial ||
      gps?.state is MyPositionLoading ||
      (gps?.state.isRunning == true && gps?.state.eventId == null);

  bool current(BuildContext context) =>
      context.mounted &&
      session == context.read<AuthBloc?>()?.state.authSession?.key &&
      library == context.read<OfflineLibrary?>() &&
      library?.closed != true &&
      (library == null || library!.session == session) &&
      gps == context.read<MyPositionBloc?>();

  Future<bool> pause(BuildContext context, {int? onlyEvent}) async {
    if (!current(context) ||
        busy ||
        library?.active != local ||
        gps?.state != _state) {
      return false;
    }
    final log =
        local ?? (sharing == null ? null : library?.sharedDraft(sharing!));
    if (sharing != null && (onlyEvent == null || onlyEvent == sharing)) {
      if (!await gps!.stopSharing(sharing!)) return false;
    } else if (local != null &&
        (onlyEvent == null || onlyEvent == local!.event)) {
      if (!await library!.pauseRecording(local!)) return false;
    }
    if (onlyEvent == null &&
        active &&
        library != null &&
        (log == null || !await library!.rememberPause(log))) {
      return false;
    }
    return context.mounted &&
        current(context) &&
        !busy &&
        (onlyEvent != null ||
            (library?.active == null && gps?.state.isRunning != true));
  }
}

void showRideIssue(BuildContext context, String message) {
  showGlassConfirmationDialog(
    context: context,
    title: 'Vérifier la balade',
    message: message,
    confirmLabel: 'Compris',
    showCancel: false,
  );
}

/// All voluntary account changes go through this gate. A forced revocation
/// must still disconnect immediately, without requiring user interaction.
Future<bool> prepareSessionChange(
  BuildContext context, {
  String? signOut,
}) async {
  final ride = RidePause.capture(context);
  if (ride.session == null) return signOut == null;
  if (ride.busy) {
    showRideIssue(
      context,
      'Le GPS est en cours de mise à jour. Réessayez dans un instant.',
    );
    return false;
  }
  if (!ride.active && signOut == null) return true;
  final name =
      ride.local?.name ??
      (ride.sharing == null
          ? null
          : ride.library?.sharedDraft(ride.sharing!)?.name);
  final action = signOut == null ? 'Changer de compte' : 'Déconnecter $signOut';
  final confirmed = await showGlassConfirmationDialog(
    context: context,
    title: ride.active ? 'Balade en cours' : 'Déconnexion',
    message: ride.active
        ? '${name == null ? '' : '$name\n\n'}$action mettra le GPS en pause. '
              '${ride.sharing != null ? 'Le partage de position s’arrêtera. ' : ''}'
              'Le tracé sera conservé sur ce téléphone. Vous pourrez le reprendre avec ce compte.'
        : '$action ?',
    cancelLabel: ride.active ? 'Rester sur la balade' : 'Annuler',
    confirmLabel: !ride.active
        ? 'Se déconnecter'
        : signOut == null
        ? 'Mettre en pause et changer'
        : 'Mettre en pause et me déconnecter',
    destructiveConfirm: signOut != null,
  );
  if (confirmed != true || !context.mounted) return false;
  if (await ride.pause(context)) return true;
  if (context.mounted && ride.current(context)) {
    showRideIssue(
      context,
      'Compte inchangé. Mise en pause ou sauvegarde non confirmée. Vérifiez la balade.',
    );
  }
  return false;
}
