import 'dart:io';

import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/personal_sync.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_photo_dialog.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Local copies from deleted rides stay in their owner's private library.
class RetainedPhotos extends StatelessWidget {
  const RetainedPhotos({super.key, required this.library, required this.sync});

  final OfflineLibrary library;
  final PersonalSync sync;

  bool get _active =>
      !library.closed &&
      library.privateSync == sync &&
      library.personalOwner == sync.owner;

  Future<void> _export(BuildContext page, File photo) async {
    if (!_active) return;
    try {
      await SharePlus.instance.share(ShareParams(files: [XFile(photo.path)]));
    } catch (_) {
      if (_active && page.mounted) {
        Toast.showErrorToast(page, 'Export impossible.');
      }
    }
  }

  Future<void> _remove(BuildContext page, File photo) async {
    if (!_active) return;
    final confirm = await showGlassConfirmationDialog(
      context: page,
      title: 'Effacer la photo ?',
      message: 'Cette copie existe uniquement sur ce téléphone. La suppression est définitive.',
      confirmLabel: 'Supprimer',
      destructiveConfirm: true,
    );
    if (!_active || !page.mounted || confirm != true) return;
    try {
      await sync.deleteRetained(photo);
      if (_active && page.mounted && ModalRoute.isCurrentOf(page) == true) {
        Navigator.pop(page);
      }
    } on IOException {
      if (_active && page.mounted) {
        Toast.showErrorToast(page, 'Suppression impossible.');
      }
    }
  }

  void _open(BuildContext context, File photo) {
    if (!_active) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ListenableBuilder(
          listenable: library,
          builder: (page, _) => !_active
              ? _empty(page)
              : RidePhotoDialog(
                  title: 'Photo privée',
                  image: FileImage(photo),
                  actions: [
                    IconButton(
                      tooltip: 'Exporter la photo',
                      icon: const Icon(Icons.ios_share_rounded),
                      onPressed: () => _export(page, photo),
                    ),
                    IconButton(
                      tooltip: 'Supprimer cette photo',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => _remove(page, photo),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) => EventWorkspace(
    title: 'Photos conservées',
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(RideSpacing.inset),
        child: EmptyStatePlaceholder(
          icon: _active ? Icons.photo_library_outlined : Icons.lock_outline,
          title: _active ? 'Aucune photo conservée' : 'Compte modifié',
          subtitle: _active
              ? 'Les photos des balades supprimées sur un autre appareil apparaîtront ici.'
              : 'Revenez au carnet du compte actif.',
          actionIcon: Icons.arrow_back_rounded,
          actionLabel: 'Retour',
          onAction: () => Navigator.maybePop(context),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) {
      final photos = _active ? sync.retainedPhotos : const <File>[];
      if (photos.isEmpty) return _empty(context);
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      return EventWorkspace(
        title: 'Photos conservées',
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(RideSpacing.inset),
                child: EventPanel(
                  highlighted: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      Row(
                        spacing: 10,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            color: colors.secondary,
                          ),
                          Expanded(
                            child: Text(
                              'Sur ce téléphone uniquement',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Ces photos viennent de balades supprimées sur un autre appareil. Exportez-les pour en garder une copie.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: RideSpacing.inset,
              ),
              sliver: SliverToBoxAdapter(
                child: EventSectionTitle(
                  photos.length == 1 ? '1 photo' : '${photos.length} photos',
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                RideSpacing.inset,
                12,
                RideSpacing.inset,
                24,
              ),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 158,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: photos.length,
                itemBuilder: (_, index) => Semantics(
                  key: ValueKey(photos[index].path),
                  button: true,
                  label: 'Ouvrir la photo ${index + 1} sur ${photos.length}',
                  child: Material(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.file(
                          photos[index],
                          fit: BoxFit.cover,
                          cacheWidth: 340,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.broken_image_outlined,
                            color: colors.onSecondaryContainer,
                            semanticLabel: 'Image indisponible',
                          ),
                        ),
                        Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            onTap: () => _open(context, photos[index]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
