import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

import '../photo_sheet_header.dart';
import 'image_picker_choice_list.dart';
import 'image_picker_selected_images_list.dart';
import 'photo_source.dart';
import 'profile_crop.dart';

export 'image_picker_selected_images_list.dart' show photoPreviewProvider;
export 'photo_source.dart' show PhotoPurpose;

class PhotoPickerFailure implements Exception {
  const PhotoPickerFailure(this.message);

  final String message;
}

Future<T?> showPhotoSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    // The default sheet drag calls Navigator.pop even during an upload.
    // Only the header dismisses on swipe so the photo can be panned freely.
    enableDrag: false,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x99061118),
    constraints: const BoxConstraints(maxWidth: 560),
    builder: builder,
  );
}

/// Returns the confirmed file to local editors. Each editor keeps ownership
/// of its storage, compression and privacy checks.
Future<File?> pickPhoto(
  BuildContext context, {
  required PhotoPurpose purpose,
  double? maxDimension,
  bool Function()? canPick,
}) => showPhotoSheet<File>(
  context,
  builder: (sheet) => ImagePickerModal(
    purpose: purpose,
    canPick: canPick,
    picker: (source) =>
        choosePhotos(source, purpose, maxDimension: maxDimension),
    onSubmit: (files) => Navigator.pop(sheet, files.single),
  ),
);

class ImagePickerModal extends StatefulWidget {
  const ImagePickerModal({
    super.key,
    required this.purpose,
    required this.onSubmit,
    this.options,
    this.picker,
    this.canPick,
    this.cropKey,
  });

  final PhotoPurpose purpose;
  final FutureOr<void> Function(List<File>) onSubmit;
  final Widget? options;
  final Future<List<File>> Function(ImageSource)? picker;
  final bool Function()? canPick;
  final GlobalKey<ProfileCropState>? cropKey;

  @override
  State<ImagePickerModal> createState() => _ImagePickerModalState();
}

class _ImagePickerModalState extends State<ImagePickerModal> {
  final _files = <String, File>{};
  final _scroll = ScrollController();
  bool _picking = false;
  bool _sending = false;
  double _drag = 0;
  String? _error;

  bool get _busy => _picking || _sending;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reveal({required bool preview}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(preview ? 0 : _scroll.position.maxScrollExtent);
    });
  }

  bool _canContinue() {
    if (!mounted || ModalRoute.isCurrentOf(context) != true) return false;
    if (widget.canPick?.call() == false) {
      Navigator.pop(context);
      return false;
    }
    return true;
  }

  Future<void> _pick(ImageSource source) async {
    if (_busy || !_canContinue()) return;
    setState(() {
      _error = null;
      _picking = true;
    });
    try {
      final result =
          await (widget.picker?.call(source) ??
              choosePhotos(source, widget.purpose));
      if (!_canContinue() || result.isEmpty) return;
      if (widget.purpose.multiple) {
        final added = await additionalPhotos(_files, result);
        if (!_canContinue()) return;
        for (final file in added) {
          _files[file.path] = file;
        }
      } else {
        _files
          ..clear()
          ..[result.first.path] = result.first;
      }
      _reveal(preview: true);
    } catch (_) {
      _error = source == ImageSource.gallery
          ? 'Galerie indisponible. Réessayez ou prenez une photo.'
          : 'Appareil photo indisponible. Réessayez ou ouvrez la galerie.';
      _reveal(preview: false);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    if (_busy || _files.isEmpty || !_canContinue()) return;
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      await widget.onSubmit(List.unmodifiable(_files.values));
      if (!mounted || !widget.purpose.upload) return;
      final sheet = ModalRoute.of(context);
      if (sheet is ModalBottomSheetRoute && sheet.isActive) {
        if (sheet.isCurrent) {
          Navigator.pop(context);
        } else {
          // A notification may have opened a different screen during upload.
          Navigator.of(context).removeRoute(sheet);
        }
      }
    } catch (error) {
      _error = switch (error) {
        PhotoPickerFailure(:final message) => message,
        _ when widget.purpose.upload => 'Envoi impossible. Réessayez.',
        _ => 'Photo illisible. Essayez une autre image.',
      };
      _reveal(preview: false);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _remove(File file) {
    if (_busy) return;
    setState(() {
      _error = null;
      _files.remove(file.path);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final purpose = widget.purpose;
    final count = _files.length;
    final selected = count > 0;
    final title = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => _drag = 0,
      onVerticalDragUpdate: (details) => _drag += details.delta.dy,
      onVerticalDragEnd: (details) {
        if (!_sending &&
            (_drag > 64 || details.velocity.pixelsPerSecond.dy > 500)) {
          Navigator.maybePop(context);
        }
      },
      child: PhotoSheetHeader(
        title: purpose.title,
        onClose: _sending ? null : () => Navigator.maybePop(context),
      ),
    );
    final action = selected ? _action() : null;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ContentReveal(
          ready: selected,
          resize: true,
          alignment: Alignment.topLeft,
          child: !selected
              ? Text(
                  purpose.hint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                )
              : ImagePickerSelectedImagesList(
                  files: _files.values.toList(growable: false),
                  purpose: purpose,
                  cropKey: widget.cropKey,
                  onRemove: _remove,
                ),
        ),
        const SizedBox(height: 16),
        if (_picking) ...[
          const LinearProgressIndicator(minHeight: 3),
          const SizedBox(height: 8),
        ],
        ImagePickerChoiceList(
          onPick: _pick,
          multiple: purpose.multiple,
          selected: selected,
        ),
        if (widget.options case final options?) ...[
          const SizedBox(height: 12),
          options,
        ],
        if (_error case final message?) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(message, style: TextStyle(color: scheme.error)),
          ),
        ],
      ],
    );
    return PopScope(
      canPop: !_sending,
      child: Material(
        color: scheme.primaryContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 380;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!compact) title,
                  Flexible(
                    child: SingleChildScrollView(
                      controller: _scroll,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (compact) title,
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              20,
                              selected ? 8 : 2,
                              20,
                              selected ? 4 : 16,
                            ),
                            child: AbsorbPointer(
                              absorbing: _busy,
                              child: content,
                            ),
                          ),
                          if (compact && action != null) action,
                        ],
                      ),
                    ),
                  ),
                  if (!compact && action != null) action,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _action() {
    final purpose = widget.purpose;
    final count = _files.length;
    final label = purpose.multiple
        ? 'Ajouter $count photo${count > 1 ? 's' : ''}'
        : purpose.action;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: _sending
          ? Semantics(
              liveRegion: true,
              child: Column(
                children: [
                  Text(
                    purpose.upload ? 'Envoi en cours…' : 'Préparation…',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    borderRadius: BorderRadius.circular(4),
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .secondaryContainer,
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            )
          : FilledButton.icon(
              onPressed: _picking ? null : _submit,
              icon: Icon(
                purpose.upload
                    ? Icons.cloud_upload_outlined
                    : Icons.check_rounded,
                size: 20,
              ),
              label: Text(label, textAlign: TextAlign.center),
            ),
    );
  }
}
