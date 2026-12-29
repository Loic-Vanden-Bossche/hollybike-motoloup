import 'package:hollybike/association/club_scope.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_image_details_bloc.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_image_details_event.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_image_details_state.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:hollybike/image/type/event_image_details.dart';
import 'package:hollybike/shared/widgets/report_action.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../photo_sheet_header.dart';
import 'image_details/image_gallery_details.dart';

class ImageGalleryBottomModal extends StatefulWidget {
  const ImageGalleryBottomModal({
    super.key,
    required this.image,
    this.visible = true,
    this.sideBySide = false,
    required this.onImageDeleted,
  });

  final EventImage image;
  final bool visible;
  final bool sideBySide;
  final VoidCallback onImageDeleted;

  @override
  State<ImageGalleryBottomModal> createState() =>
      _ImageGalleryBottomModalState();
}

enum _Action { share, download, delete }

class _ImageGalleryBottomModalState extends State<ImageGalleryBottomModal> {
  EventImageDetails? _details;
  bool _requested = false;
  bool _failed = false;
  _Action? _pending;

  @override
  void initState() {
    super.initState();
    if (widget.visible) _load();
  }

  @override
  void didUpdateWidget(ImageGalleryBottomModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image.id != widget.image.id) {
      _details = null;
      _requested = false;
      _failed = false;
      _pending = null;
    }
    if (widget.visible && !_requested) _load();
  }

  void _load() {
    _requested = true;
    _failed = false;
    context.read<EventImageDetailsBloc>().add(
      GetEventImageDetails(imageId: widget.image.id),
    );
  }

  void _message(String message) {
    if (!widget.visible || ModalRoute.isCurrentOf(context) != true) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _onResult(BuildContext context, EventImageDetailsState state) {
    if (state.imageId != widget.image.id) return;
    switch (state) {
      case EventImageDetailsLoadSuccess():
        setState(() => _details = state.imageDetails);
      case EventImageDetailsLoadFailure():
        setState(() => _failed = true);
      case DeleteImageSuccess():
        widget.onImageDeleted();
      case DownloadImageSuccess():
        setState(() => _pending = null);
        _message('Téléchargement de la photo lancé.');
      case ImageActionFailure():
        setState(() => _pending = null);
        _message(state.errorMessage);
      case EventImageDetailsInitial() || EventImageDetailsLoadInProgress():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final details = _details;
    final room =
        media.size.height - media.viewPadding.vertical - kToolbarHeight;
    final side = widget.sideBySide;
    final width = side
        ? (media.size.width * .48).clamp(320.0, 460.0)
        : media.size.width;
    final compact = width < media.textScaler.scale(350);
    final short = room < 360 && (!side || media.textScaler.scale(16) > 24);
    final header = PhotoSheetHeader(
      title: compact ? 'Détails' : 'Détails de la photo',
      closeLabel: 'Fermer les détails',
      showHandle: !side,
      onClose: () => Navigator.of(context).maybePop(),
      action: details == null || details.isOwner
          ? null
          : IconButton(
              tooltip: ReportAction.photo.label,
              onPressed: () => ReportAction.photo.show(
                context,
                widget.image.id,
                targetLabel:
                    'Photo n° ${widget.image.id} de '
                    '${details.owner.username} · ${details.event.name}',
              ),
              icon: const Icon(Icons.flag_outlined, size: 21),
              color: colors.onPrimaryContainer,
            ),
    );

    return BlocListener<EventImageDetailsBloc, EventImageDetailsState>(
      listener: _onResult,
      child: ConstrainedBox(
        constraints: side
            ? BoxConstraints.tightFor(width: width, height: double.infinity)
            : BoxConstraints(
                maxWidth: 580,
                // Leave enough of the frame to recognise the photo while scrolling.
                maxHeight:
                    (room * (short ? .78 : .72) + media.viewPadding.bottom)
                        .clamp(0, media.size.height),
              ),
        child: Material(
          color: colors.primaryContainer,
          borderRadius: side
              ? const BorderRadius.horizontal(left: Radius.circular(24))
              : const BorderRadius.vertical(top: Radius.circular(30)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!short) header,
                Flexible(
                  child: SingleChildScrollView(
                    key: ValueKey(widget.image.id),
                    primary: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (short) header,
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ContentReveal(
                                ready: details != null || _failed,
                                revision: _failed,
                                resize: true,
                                child: details != null
                                    ? ImageGalleryDetails(
                                        details: details,
                                        image: widget.image,
                                        visible: widget.visible,
                                      )
                                    : _failed
                                    ? _Retry(onRetry: () => setState(_load))
                                    : _Loading(active: widget.visible),
                              ),
                              PhotoFileInfo(
                                image: widget.image,
                                details: details,
                              ),
                              _actions(theme),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _actions(ThemeData theme) {
    final colors = theme.colorScheme;
    Widget icon(_Action action, IconData icon) => _pending == action
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(icon, size: 19);
    final share = TextButton.icon(
      onPressed: _pending == null ? _share : null,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: colors.secondary,
        backgroundColor: colors.secondaryContainer,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: icon(_Action.share, Icons.share_rounded),
      label: const Text('Partager', textAlign: TextAlign.center),
    );
    final save = OutlinedButton.icon(
      onPressed: _pending == null ? _download : null,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      ),
      icon: icon(_Action.download, Icons.file_download_outlined),
      label: const Text('Télécharger', textAlign: TextAlign.center),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) =>
              box.maxWidth < MediaQuery.textScalerOf(context).scale(300)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [share, save],
                )
              : Row(
                  spacing: 10,
                  children: [
                    Expanded(child: share),
                    Expanded(child: save),
                  ],
                ),
        ),
        if (_details?.isOwner == true) ...[
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: _pending == null ? _delete : null,
            style: TextButton.styleFrom(
              foregroundColor: colors.error,
              minimumSize: const Size(48, 48),
            ),
            icon: icon(_Action.delete, Icons.delete_outline_rounded),
            label: const Text('Supprimer'),
          ),
        ],
      ],
    );
  }

  Future<void> _share() async {
    final image = widget.image;
    final club = ClubScope.brandedOf(context);
    setState(() => _pending = _Action.share);
    try {
      final result = await http
          .get(Uri.parse(image.url))
          .timeout(const Duration(seconds: 20));
      if (!mounted ||
          image.id != widget.image.id ||
          club?.id != ClubScope.brandedOf(context)?.id ||
          !widget.visible ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      if (result.statusCode != 200 || result.bodyBytes.isEmpty) {
        throw const FormatException('Photo indisponible');
      }
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(result.bodyBytes, mimeType: 'image/jpeg')],
          fileNameOverrides: [
            '${club == null ? "hollybike" : "balade"}-${image.id}.jpg',
          ],
          text: club == null
              ? 'Photo partagée depuis HollyBike'
              : 'Souvenir de balade · ${club.name}',
        ),
      );
    } catch (_) {
      if (mounted && widget.image.id == image.id) {
        _message('Partage impossible. Réessayez.');
      }
    } finally {
      if (mounted && widget.image.id == image.id) {
        setState(() => _pending = null);
      }
    }
  }

  void _download() {
    setState(() => _pending = _Action.download);
    context.read<EventImageDetailsBloc>().add(
      DownloadImage(imageUrl: widget.image.url, imgId: widget.image.id),
    );
  }

  Future<void> _delete() async {
    final id = widget.image.id;
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: 'Supprimer cette photo ?',
      message: 'Elle sera retirée de la sortie et du film souvenir. Cette action est définitive.',
      cancelLabel: 'Annuler',
      confirmLabel: 'Supprimer',
      destructiveConfirm: true,
    );
    if (!mounted ||
        confirmed != true ||
        id != widget.image.id ||
        _details?.isOwner != true) {
      return;
    }
    setState(() => _pending = _Action.delete);
    context.read<EventImageDetailsBloc>().add(DeleteImage(imageId: id));
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 176),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.photo_outlined, size: 34, color: colors.secondary),
            const SizedBox(height: 10),
            const Text('Chargement des détails…'),
            const SizedBox(height: 12),
            if (active)
              const SizedBox(width: 100, child: LinearProgressIndicator()),
          ],
        ),
      ),
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Column(
      children: [
        const Text(
          'Impossible de charger les détails de cette photo.',
          textAlign: TextAlign.center,
        ),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Réessayer'),
        ),
      ],
    ),
  );
}
