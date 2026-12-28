import 'dart:io';

import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/personal_sync.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Local copies from deleted rides stay in their owner's private library.
class RetainedPhotos extends StatelessWidget {
  const RetainedPhotos({super.key, required this.library, required this.sync});

  final OfflineLibrary library;
  final PersonalSync sync;

  bool get _active => !library.closed && library.privateSync == sync;

  Future<void> _open(BuildContext context, File photo) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (page) => Scaffold(
          appBar: AppBar(
            title: const Text('Photo privée'),
            actions: [
              IconButton(
                tooltip: 'Exporter la photo',
                icon: const Icon(Icons.ios_share_rounded),
                onPressed: () async {
                  if (!_active) return;
                  try {
                    await SharePlus.instance.share(
                      ShareParams(files: [XFile(photo.path)]),
                    );
                  } catch (_) {
                    if (page.mounted) {
                      Toast.showErrorToast(page, 'Export impossible.');
                    }
                  }
                },
              ),
              IconButton(
                tooltip: 'Supprimer cette photo',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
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
                    if (page.mounted) Navigator.pop(page);
                  } on IOException {
                    if (page.mounted) {
                      Toast.showErrorToast(page, 'Suppression impossible.');
                    }
                  }
                },
              ),
            ],
          ),
          body: Center(
            child: InteractiveViewer(
              maxScale: 5,
              child: Image.file(
                photo,
                errorBuilder: (_, _, _) => const Text('Photo illisible.'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Photos conservées')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: library,
        builder: (_, _) {
          final photos = _active ? sync.retainedPhotos : const <File>[];
          if (photos.isEmpty) {
            return const Center(child: Text('Aucune photo conservée.'));
          }
          return Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Ces balades ont été supprimées sur un autre appareil. Leurs photos restent privées sur ce téléphone.',
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 158,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: photos.length,
                  itemBuilder: (_, index) => InkWell(
                    onTap: () => _open(context, photos[index]),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.file(
                        photos[index],
                        fit: BoxFit.cover,
                        cacheWidth: 340,
                        semanticLabel: 'Ouvrir la photo ${index + 1}',
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
