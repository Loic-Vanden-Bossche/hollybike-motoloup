import 'package:hollybike/offline/journal_transfer.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

import 'retained_photos.dart';
import 'solo_ride.dart';

class PersonalSyncStatus extends StatelessWidget {
  const PersonalSyncStatus({
    super.key,
    required this.library,
    this.ride,
    this.importOnly = false,
  });

  final OfflineLibrary library;
  final SoloRide? ride;
  final bool importOnly;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) {
      final sync = library.privateSync;
      final item = ride;
      if (sync == null ||
          library.closed ||
          item != null && item.owner != sync.owner) {
        return const SizedBox.shrink();
      }
      final legacy = item == null
          ? sync.legacy.toList()
          : [if (item.revision == null) item];
      final canImport = legacy.isNotEmpty;
      final retained = item == null ? sync.retainedPhotos.length : 0;
      if (importOnly && !canImport && retained == 0 && sync.error == null) {
        return const SizedBox.shrink();
      }
      final many = legacy.length > 1;
      final pending = item == null
          ? sync.pending
          : item.synced
          ? 0
          : 1;
      final error = item == null ? sync.error : sync.errorFor(item);
      final progress = item == null ? null : sync.progressFor(item);
      final individualFailure = item != null && sync.failed.contains(item);
      final syncing =
          sync.running &&
          (item == null || !item.synced || item.missingTrack || error != null);
      final title = canImport
          ? many
                ? '${legacy.length} balades sur ce téléphone uniquement'
                : 'Une balade sur ce téléphone uniquement'
          : syncing
          ? 'Synchronisation privée…'
          : error != null
          ? 'Synchronisation à vérifier'
          : pending > 0
          ? pending == 1
                ? 'Une modification en attente'
                : '$pending modifications en attente'
          : item != null
          ? 'Sauvegardée sur votre compte privé'
          : 'Carnet privé à jour';
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      Future<void> approve() async {
        final accepted = await showGlassConfirmationDialog(
          context: context,
          title: many
              ? 'Sauvegarder ces ${legacy.length} balades ?'
              : 'Sauvegarder cette balade ?',
          message: 'Votre compte privé conservera le tracé GPS, les horaires, la vitesse, le dénivelé et la moto. Vous pourrez les retrouver sur vos autres appareils. Le club n’y aura pas accès. Les photos resteront sur ce téléphone.',
          confirmLabel: 'Synchroniser',
          cancelLabel: 'Garder en local',
        );
        if (accepted == true &&
            context.mounted &&
            !library.closed &&
            library.privateSync == sync) {
          await sync.importLegacy(legacy);
        }
      }

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Material(
          color: colors.secondary.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  spacing: 10,
                  children: [
                    Icon(
                      canImport
                          ? Icons.cloud_upload_outlined
                          : error != null || pending > 0
                          ? Icons.cloud_off_outlined
                          : Icons.cloud_done_outlined,
                      color: colors.secondary,
                      size: 22,
                    ),
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleSmall),
                    ),
                    if (syncing)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else if (!canImport)
                      IconButton(
                        tooltip: individualFailure
                            ? 'Réessayer cette balade'
                            : 'Synchroniser mes balades privées',
                        icon: const Icon(Icons.sync_rounded),
                        onPressed: sync.running
                            ? null
                            : () => individualFailure
                                  ? sync.retry(item)
                                  : sync.refresh(),
                      ),
                  ],
                ),
                if (progress != null && pending > 0) ...[
                  LinearProgressIndicator(
                    value: progress.received / progress.total,
                  ),
                  Text(progress.label),
                  if (!syncing)
                    OutlinedButton.icon(
                      onPressed: sync.running
                          ? null
                          : () => individualFailure
                                ? sync.retry(item)
                                : sync.refresh(),
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: const Text('Reprendre l’envoi'),
                    ),
                ],
                if (error != null && !syncing) Text(error),
                if (item == null && !syncing)
                  for (final ride in sync.failed)
                    TextButton.icon(
                      onPressed: () => sync.retry(ride),
                      icon: const Icon(Icons.sync_rounded),
                      label: Text('Réessayer · ${ride.name}'),
                    ),
                if (retained > 0)
                  TextButton.icon(
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(
                      'Photos conservées sur ce téléphone · $retained',
                    ),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) =>
                            RetainedPhotos(library: library, sync: sync),
                      ),
                    ),
                  ),
                if (canImport)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.lock_outline_rounded, size: 18),
                      label: const Text('Sauvegarder sur mon compte'),
                      onPressed: approve,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
