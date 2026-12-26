import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

class ImagePickerChoiceList extends StatelessWidget {
  const ImagePickerChoiceList({
    super.key,
    required this.onPick,
    required this.multiple,
    required this.selected,
  });

  final ValueChanged<ImageSource> onPick;
  final bool multiple;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget option(ImageSource source, IconData icon, String label) {
      final accent = source == ImageSource.gallery
          ? scheme.secondary
          : scheme.tertiary;
      return InkWell(
        onTap: () => onPick(source),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: selected ? 8 : 12,
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: selected ? 17 : 21,
                backgroundColor: accent.withValues(alpha: .13),
                child: Icon(icon, size: selected ? 20 : 23, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: scheme.onPrimaryContainer,
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      color: scheme.primary,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          option(
            ImageSource.gallery,
            multiple
                ? Icons.collections_outlined
                : Icons.photo_library_outlined,
            'Galerie',
          ),
          Divider(
            height: 1,
            indent: selected ? 60 : 68,
            color: scheme.outlineVariant.withValues(alpha: .45),
          ),
          option(
            ImageSource.camera,
            Icons.photo_camera_outlined,
            'Prendre une photo',
          ),
        ],
      ),
    );
  }
}
