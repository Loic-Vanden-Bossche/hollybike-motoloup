import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_view/photo_view.dart';

/// Both local field photos and remote receipts use the same zoom controls.
class RidePhotoDialog extends StatelessWidget {
  const RidePhotoDialog({super.key, required this.image, required this.title});

  final ImageProvider image;
  final String title;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Dialog.fullscreen(
      backgroundColor: c.photoBackdrop,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: c.photoInk),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fermer',
                    style: IconButton.styleFrom(
                      backgroundColor: c.photoInk.withValues(alpha: .12),
                      foregroundColor: c.photoInk,
                    ),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PhotoView(
                backgroundDecoration: BoxDecoration(color: c.photoBackdrop),
                initialScale: PhotoViewComputedScale.contained,
                imageProvider: image,
                minScale: PhotoViewComputedScale.contained,
                maxScale: PhotoViewComputedScale.covered * 2,
                loadingBuilder: (_, _) => Center(
                  child: CircularProgressIndicator(
                    color: c.photoInk,
                    semanticsLabel: 'Chargement de l’image',
                  ),
                ),
                errorBuilder: (_, _, _) => Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      spacing: 10,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          color: c.photoInk,
                          size: 36,
                        ),
                        Text(
                          'Image indisponible.',
                          style: TextStyle(color: c.photoInk),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
