/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

import '../../bloc/event_images_bloc/event_my_images_bloc.dart';
import '../../bloc/event_images_bloc/event_my_images_event.dart';

class EventImagePickerModal extends StatefulWidget {
  const EventImagePickerModal({super.key, required this.isImagesPublic});

  final bool? isImagesPublic;

  @override
  State<EventImagePickerModal> createState() => _EventImagePickerModalState();
}

class _EventImagePickerModalState extends State<EventImagePickerModal> {
  bool _shareLocation = true;

  @override
  Widget build(BuildContext context) => ImagePickerModal(
    purpose: PhotoPurpose.memories,
    canPick: () => widget.isImagesPublic != null,
    options: PhotoLocationOption(
      isImagesPublic: widget.isImagesPublic,
      value: _shareLocation,
      onChanged: (value) => setState(() => _shareLocation = value),
    ),
    onSubmit: (images) async {
      final bloc = context.read<EventMyImagesBloc>();
      final upload = UploadEventImages(
        images: images,
        shareLocation: _shareLocation,
      );
      bloc.add(upload);
      await upload.waitForUpload(bloc.stream);
    },
  );
}

class PhotoLocationOption extends StatelessWidget {
  const PhotoLocationOption({
    super.key,
    required this.isImagesPublic,
    required this.value,
    required this.onChanged,
  });

  final bool? isImagesPublic;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.primary,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (isImagesPublic case final public?) ...[
            ContentReveal(
              revision: public,
              resize: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(
                      public
                          ? Icons.groups_outlined
                          : Icons.lock_outline_rounded,
                      size: 22,
                      color: public ? scheme.secondary : scheme.tertiary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        public
                            ? 'Visibles par toute l’association'
                            : 'Visibles uniquement par les inscrits',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: .45),
            ),
          ],
          CheckboxListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            minLeadingWidth: 22,
            minVerticalPadding: 14,
            horizontalTitleGap: 12,
            titleAlignment: ListTileTitleAlignment.top,
            secondary: Icon(
              value ? Icons.map_outlined : Icons.location_off_outlined,
              size: 22,
              color: value ? scheme.secondary : scheme.onPrimaryContainer,
            ),
            value: value,
            tileColor: value ? scheme.secondaryContainer : scheme.primary,
            activeColor: scheme.secondary,
            checkColor: scheme.onSecondary,
            onChanged: onChanged == null
                ? null
                : (next) => onChanged!(next ?? false),
            title: Text(
              'Partager le lieu et la date',
              style: theme.textTheme.titleSmall,
            ),
            subtitle: ContentReveal(
              revision: value,
              resize: true,
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  value
                      ? 'Si disponibles, ces données sont envoyées au serveur et visibles sur la carte de la sortie.'
                      : 'Ces données sont retirées avant l’envoi. Les originaux restent intacts.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimaryContainer,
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
