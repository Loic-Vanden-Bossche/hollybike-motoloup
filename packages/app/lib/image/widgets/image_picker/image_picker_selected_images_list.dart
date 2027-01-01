import 'dart:io';

import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

import 'photo_source.dart';
import 'profile_crop.dart';

ImageProvider photoPreviewProvider(File file, PhotoPurpose purpose) {
  final limit = purpose.multiple ? 360 : 1280;
  return ResizeImage(
    FileImage(file),
    width: limit,
    height: limit,
    policy: ResizeImagePolicy.fit,
  );
}

class ImagePickerSelectedImagesList extends StatelessWidget {
  const ImagePickerSelectedImagesList({
    super.key,
    required this.files,
    required this.purpose,
    required this.onRemove,
    this.cropKey,
  });

  final List<File> files;
  final PhotoPurpose purpose;
  final ValueChanged<File> onRemove;
  final GlobalKey<ProfileCropState>? cropKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (purpose.multiple) {
      // Leave the next thumbnail peeking into the row on phone screens.
      final side = files.length > 3 ? 96.0 : 110.0;
      return SizedBox(
        height: side,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: files.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, index) =>
              SizedBox.square(dimension: side, child: _preview(context, index)),
        ),
      );
    }
    final avatar = purpose == PhotoPurpose.profile;
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: purpose.document
              ? 248
              : avatar
              ? 208
              : 190,
          child: _preview(context, 0),
        ),
        if (avatar) ...[
          const SizedBox(height: 8),
          Text(
            'Déplacez ou zoomez pour ajuster le cadrage.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
        ],
      ],
    );
  }

  Widget _preview(BuildContext context, int index) {
    final file = files[index];
    final provider = photoPreviewProvider(file, purpose);
    final avatar = purpose == PhotoPurpose.profile;
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (avatar) ...[
            const RideBackdrop(),
            Center(
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.secondary, width: 2),
                ),
                padding: const EdgeInsets.all(2),
                child: SizedBox.square(
                  dimension: 180,
                  child: ProfileCrop(key: cropKey, image: provider),
                ),
              ),
            ),
          ] else
            Material(
              color: scheme.primary,
              child: InkWell(
                onTap: () => _inspect(context, file),
                child: Image(
                  image: provider,
                  frameBuilder: fadeImageFrame,
                  semanticLabel: 'Agrandir la photo ${index + 1}',
                  fit: purpose.document || purpose == PhotoPurpose.club
                      ? BoxFit.contain
                      : BoxFit.cover,
                  errorBuilder: (_, _, _) => Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: scheme.secondary,
                      semanticLabel: 'Photo illisible',
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              tooltip: purpose.multiple
                  ? 'Retirer la photo ${index + 1}'
                  : 'Retirer la photo',
              onPressed: () => onRemove(file),
              icon: CircleAvatar(
                radius: 15,
                backgroundColor: scheme.photoBackdrop.withAlpha(222),
                child: Icon(
                  Icons.close_rounded,
                  color: scheme.photoInk,
                  size: 18,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _inspect(BuildContext context, File file) => showDialog<void>(
    context: context,
    useSafeArea: false,
    builder: (context) {
      final colors = Theme.of(context).colorScheme;
      return Dialog.fullscreen(
        backgroundColor: colors.photoBackdrop,
        child: Stack(
          fit: StackFit.expand,
          children: [
            InteractiveViewer(
              maxScale: 5,
              child: Image(
                image: ResizeImage(
                  FileImage(file),
                  width: 2048,
                  height: 2048,
                  policy: ResizeImagePolicy.fit,
                ),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Center(
                  child: Text(
                    'Photo illisible',
                    style: TextStyle(color: colors.photoInk),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Material(
                  color: colors.photoBackdrop.withAlpha(220),
                  shape: const CircleBorder(),
                  child: CloseButton(color: colors.photoInk),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
