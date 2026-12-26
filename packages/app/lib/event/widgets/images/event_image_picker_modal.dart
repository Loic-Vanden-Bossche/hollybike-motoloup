/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:material_ui/material_ui.dart';

import '../../bloc/event_images_bloc/event_my_images_bloc.dart';
import '../../bloc/event_images_bloc/event_my_images_event.dart';
import 'event_images_visibility_dialog.dart';

class EventImagePickerModal extends StatefulWidget {
  const EventImagePickerModal({
    super.key,
    required this.isImagesPublic,
    this.picker,
    this.readVisibility,
    this.onUploaded,
  });

  final bool? isImagesPublic;
  final Future<List<File>> Function(ImageSource)? picker;
  final Future<bool?> Function()? readVisibility;
  final VoidCallback? onUploaded;

  @override
  State<EventImagePickerModal> createState() => _EventImagePickerModalState();
}

class _EventImagePickerModalState extends State<EventImagePickerModal> {
  bool _shareLocation = true;
  bool? _choice;

  Future<void> _submit(List<File> images) async {
    final bloc = context.read<EventMyImagesBloc>();
    final visible = widget.isImagesPublic;
    if (visible == null || bloc.isClosed) {
      throw const PhotoPickerFailure('Participation indisponible.');
    }
    final audience = _choice ?? visible;
    final shareLocation = _shareLocation;
    // The film may have been opened from home without a live event screen.
    final readVisibility = widget.readVisibility;
    final current = readVisibility == null ? visible : await readVisibility();
    if (!mounted || current == null || bloc.isClosed) {
      throw const PhotoPickerFailure('Participation indisponible.');
    }
    if (_choice == null && current != visible) {
      setState(() => _choice = current);
      throw const PhotoPickerFailure(
        'La visibilité a changé. Vérifiez qui peut voir les photos avant l’envoi.',
      );
    }
    try {
      await bloc.saveVisibility(audience, current: current);
    } catch (_) {
      throw const PhotoPickerFailure(
        'Visibilité non confirmée. Aucune photo envoyée. Réessayez.',
      );
    }
    if (!mounted || widget.isImagesPublic == null || bloc.isClosed) {
      throw const PhotoPickerFailure('Participation indisponible.');
    }
    final upload = UploadEventImages(
      images: images,
      shareLocation: shareLocation,
    );
    bloc.add(upload);
    try {
      await upload.waitForUpload(bloc.stream);
    } catch (_) {
      if (current == audience) rethrow;
      throw const PhotoPickerFailure(
        'Visibilité mise à jour. Échec de l’envoi des photos. Réessayez.',
      );
    }
    if (mounted) widget.onUploaded?.call();
  }

  @override
  Widget build(BuildContext context) => ImagePickerModal(
    purpose: PhotoPurpose.memories,
    picker: widget.picker,
    canPick: () => widget.isImagesPublic != null,
    options: PhotoImportOptions(
      isImagesPublic: widget.isImagesPublic == null
          ? null
          : _choice ?? widget.isImagesPublic,
      onAudienceChanged: (choice) => setState(() => _choice = choice),
      shareLocation: _shareLocation,
      onLocationChanged: (value) => setState(() => _shareLocation = value),
    ),
    onSubmit: _submit,
  );
}

class PhotoImportOptions extends StatelessWidget {
  const PhotoImportOptions({
    super.key,
    required this.isImagesPublic,
    required this.onAudienceChanged,
    required this.shareLocation,
    required this.onLocationChanged,
  });

  final bool? isImagesPublic;
  final ValueChanged<bool> onAudienceChanged;
  final bool shareLocation;
  final ValueChanged<bool> onLocationChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isImagesPublic case final current?) ...[
          Text('Qui peut voir mes photos ?', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          PhotoAudienceChoices(isPublic: current, onChanged: onAudienceChanged),
          const SizedBox(height: 16),
        ],
        Material(
          color: scheme.primary,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: CheckboxListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            minLeadingWidth: 22,
            minVerticalPadding: 14,
            horizontalTitleGap: 12,
            titleAlignment: ListTileTitleAlignment.top,
            secondary: Icon(
              shareLocation ? Icons.map_outlined : Icons.location_off_outlined,
              size: 22,
              color: shareLocation
                  ? scheme.secondary
                  : scheme.onPrimaryContainer,
            ),
            value: shareLocation,
            tileColor: shareLocation
                ? scheme.secondaryContainer
                : scheme.primary,
            activeColor: scheme.secondary,
            checkColor: scheme.onSecondary,
            onChanged: (next) => onLocationChanged(next ?? false),
            title: Text(
              'Partager le lieu et la date',
              style: theme.textTheme.titleSmall,
            ),
            subtitle: ContentReveal(
              revision: shareLocation,
              resize: true,
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  shareLocation
                      ? 'Si disponibles, ces données sont envoyées au serveur et visibles sur la carte de la sortie.'
                      : 'Ces données sont retirées avant l’envoi. Les originaux restent intacts.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
