import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../solo/solo_page.dart';
import 'entry.dart';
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

  /// A failed account change must never restart GPS or club sharing without
  /// consent. Only allow recovery of the original journal in its own session.
  Future<void> offerRecovery(BuildContext context, String error) async {
    final store = library;
    if (!active ||
        store == null ||
        !current(context) ||
        store.active != null ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final solo = local?.isPersonal == true ? store.personal : null;
    final event = sharing ?? (local?.isPersonal == false ? local?.event : null);
    if (solo == null && event == null) return;
    final open = await showGlassConfirmationDialog(
      context: context,
      title: 'Balade en pause',
      message:
          '$error\n\nLe GPS reste en pause. '
          '${sharing == null ? '' : 'Le partage de position est arrêté. '}'
          'Ouvrez la balade pour choisir de la reprendre.',
      confirmLabel: 'Retrouver ma balade',
      cancelLabel: 'Rester ici',
    );
    if (open != true ||
        !context.mounted ||
        !current(context) ||
        store.active != null) {
      return;
    }
    if (solo != null && store.personal == solo) {
      await openPersonal(context, ride: solo);
    } else if (event != null) {
      await openOffline(context, store, event);
    }
  }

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
  AuthSession? successor,
  ValueChanged<bool>? onQuitAll,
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
  final message = ride.active
      ? '${name == null ? '' : '$name\n\n'}$action mettra le GPS en pause. '
            '${ride.sharing != null ? 'Le partage de position s’arrêtera. ' : ''}'
            'Le tracé sera conservé sur ce téléphone. Vous pourrez le reprendre avec ce compte.'
      : '$action ?';
  var all = false;
  final confirmed = await showGlassConfirmationDialog(
    context: context,
    title: ride.active ? 'Balade en cours' : 'Déconnexion',
    message: message,
    content: successor == null || onQuitAll == null
        ? null
        : StatefulBuilder(
            builder: (context, update) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message),
                const SizedBox(height: 12),
                Text(
                  all
                      ? 'Les sessions enregistrées sur ce téléphone seront déconnectées.'
                      : 'Vous continuerez avec ${successor.email} sur ${Uri.tryParse(successor.host)?.authority ?? successor.host}.',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: all,
                  title: const Text('Quitter tous les comptes'),
                  onChanged: (value) => update(() => all = value == true),
                ),
              ],
            ),
          ),
    cancelLabel: ride.active ? 'Rester sur la balade' : 'Annuler',
    confirmLabel: !ride.active
        ? 'Se déconnecter'
        : signOut == null
        ? 'Mettre en pause et changer'
        : 'Mettre en pause et me déconnecter',
    destructiveConfirm: signOut != null,
  );
  if (confirmed != true || !context.mounted) return false;
  if (await ride.pause(context)) {
    onQuitAll?.call(all);
    return true;
  }
  if (context.mounted && ride.current(context)) {
    showRideIssue(
      context,
      'Compte inchangé. Mise en pause ou sauvegarde non confirmée. Vérifiez la balade.',
    );
  }
  return false;
}
