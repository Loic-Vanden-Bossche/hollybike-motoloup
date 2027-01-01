import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

/// Bind the journal before loading the route. Sharing a GPS stream with a
/// different ride does not give guidance permission to finish that ride.
class GuideRecording {
  final OfflineLibrary library;
  final MyPositionBloc? gps;
  final SoloRide? ride;
  final Recording? _log;

  GuideRecording(
    this.library, {
    this.gps,
    this.ride,
    int? eventId,
    int? stepId,
    bool regrouping = false,
  }) : _log = ride == null
           ? _clubJournal(library, eventId, stepId, regrouping)
           : ride.journal;

  static Recording? _clubJournal(
    OfflineLibrary library,
    int? event,
    int? step,
    bool regrouping,
  ) {
    if (event == null || event <= 0) return null;
    if (!regrouping) return library.journal(event, step);
    // A group meeting belongs to an event, not to an individual stage.
    return library.active?.event == event
        ? library.active
        : library.sharedDraft(event);
  }

  bool get sharing => gps?.state.isRunning == true;

  bool get linked {
    final log = _log;
    if (log == null || log.pending || library.closed) return false;
    if (log.isPersonal) {
      return !sharing &&
          library.active == log &&
          library.personal == ride &&
          ride?.journal == log;
    }
    if (library.journal(log.event, log.step) != log) return false;
    // A former live journal can be resumed on this device without sharing.
    if (!sharing) return library.active == log;
    return log.shared &&
        gps?.state.eventId == log.event &&
        library.active == null &&
        library.sharedDraft(log.event) == log;
  }

  String get continues {
    if (sharing) {
      return linked
          ? 'L’enregistrement et le partage avec le groupe continuent.'
          : 'Le partage de position reste actif.';
    }
    if (library.active != null) {
      return linked
          ? 'Le GPS continue d’enregistrer votre tracé.'
          : 'L’enregistrement de l’autre balade continue.';
    }
    return 'Les indications et la voix s’arrêtent. Aucun enregistrement en cours.';
  }

  String get finishDescription {
    if (ride != null) {
      return 'Le GPS s’arrête. Le tracé sera synchronisé avec votre compte privé. Les photos restent sur ce téléphone.';
    }
    return sharing
        ? 'L’enregistrement et le partage s’arrêtent. Le tracé sera synchronisé avec la sortie.'
        : 'L’enregistrement s’arrête. Le tracé sera synchronisé avec la sortie.';
  }

  String? get unavailable {
    if (library.starting) return 'Enregistrement en cours de mise à jour…';
    if (ride != null && ride!.meters < 10) {
      return 'Disponible dès 10 m enregistrés.';
    }
    if ((_log?.fixes.length ?? 0) < 2) {
      return 'En attente de deux points GPS.';
    }
    return null;
  }

  Future<void> refresh() async {
    // The background service writes shared journals from a different isolate.
    // Only read the file here if we still need the two-point minimum.
    final log = _log;
    if (log == null || !linked || !sharing || log.fixes.length >= 2) return;
    try {
      await library.reloadLive();
    } on FormatException {
      // An unreadable draft must stay ineligible for finishing.
    }
  }

  Future<bool> finish(BuildContext context) async {
    final log = _log;
    bool current() =>
        context.mounted &&
        !library.closed &&
        context.read<OfflineLibrary?>() == library &&
        context.read<MyPositionBloc?>() == gps;
    if (log == null || !current() || !linked || unavailable != null) {
      return false;
    }
    if (ride case final solo?) {
      await library.savePersonal(solo);
      return current() &&
          !sharing &&
          library.active == null &&
          solo.saved &&
          library.soloRides.contains(solo);
    }
    if (sharing) {
      // The helper reports whether it handled the request, even on failure.
      if (!await finishJournal(context, log.event, log.step, show: false)) {
        return false;
      }
    } else {
      await library.finish(log);
    }
    final next = library.journal(log.event, log.step);
    return current() &&
        !sharing &&
        library.active == null &&
        (next == null
            ? library.completed.contains((log.event, log.step))
            : next.pending && identical(next.meta, log.meta));
  }
}

/// Kept on the guidance route so the GPS can dismiss this choice on movement.
class GuideExit extends StatelessWidget {
  final ThemeData theme;
  final bool saving, arrived;
  final String? error;
  final GuideRecording? recording;
  final VoidCallback onCancel, onStop, onFinish;

  const GuideExit({
    super.key,
    required this.theme,
    required this.arrived,
    required this.recording,
    required this.saving,
    required this.error,
    required this.onCancel,
    required this.onStop,
    required this.onFinish,
  });

  @override
  Widget build(BuildContext context) {
    final c = theme.colorScheme;
    Widget choices() {
      final linked = recording?.linked == true;
      final unavailable = recording?.unavailable;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Quitter le guidage ?', style: theme.textTheme.titleMedium),
          const SizedBox(height: 16),
          if (saving) ...[
            const Text('Sauvegarde de la balade…'),
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ] else ...[
            if (error != null) ...[
              Text(error!, style: TextStyle(color: c.error)),
              const SizedBox(height: 12),
            ],
            RideSheetOption(
              icon: Icons.navigation_outlined,
              title: 'Arrêter le guidage',
              subtitle:
                  recording?.continues ??
                  'Les indications et la voix s’arrêtent.',
              onTap: onStop,
            ),
            if (linked)
              RideSheetOption(
                icon: Icons.flag_rounded,
                title: 'Terminer la balade',
                subtitle: unavailable ?? recording!.finishDescription,
                onTap: unavailable == null ? onFinish : null,
              ),
            const SizedBox(height: 8),
            FilledButton(
              autofocus: true,
              onPressed: onCancel,
              child: Text(
                arrived ? 'Retour à la carte' : 'Continuer le guidage',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      );
    }

    return Theme(
      data: theme,
      child: Stack(
        children: [
          ModalBarrier(
            color: c.isClub
                ? (c.brightness == Brightness.dark ? c.surface : c.onPrimary)
                      .withValues(alpha: .64)
                : Colors.black54,
            dismissible: !saving,
            onDismiss: onCancel,
            semanticsLabel: MaterialLocalizations.of(context)
                .modalBarrierDismissLabel,
          ),
          SafeArea(
            child: ContentReveal(
              animateOnMount: true,
              child: Dialog(
                backgroundColor: c.primaryContainer,
                constraints: const BoxConstraints(maxWidth: 480),
                insetPadding: const EdgeInsets.all(16),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: recording == null
                      ? choices()
                      : ListenableBuilder(
                          listenable: recording!.library,
                          builder: (context, _) => choices(),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
