/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:hollybike/shared/widgets/report_action.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_image_details_bloc.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_image_details_event.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_image_details_state.dart';
import 'package:hollybike/image/type/event_image_details.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:hollybike/ui/widgets/modal/glass_bottom_modal.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:http/http.dart';
// ignore: depend_on_referenced_packages
import 'package:path/path.dart' as path;
import 'package:share_plus/share_plus.dart';

import '../../type/event_image.dart';
import 'image_details/image_gallery_details.dart';

class ImageGalleryBottomModal extends StatefulWidget {
  final EventImage image;
  final void Function() onImageDeleted;

  const ImageGalleryBottomModal({
    super.key,
    required this.image,
    required this.onImageDeleted,
  });

  @override
  State<ImageGalleryBottomModal> createState() =>
      _ImageGalleryBottomModalState();
}

class _ImageGalleryBottomModalState extends State<ImageGalleryBottomModal> {
  bool? _isImageOwner;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  @override
  void didUpdateWidget(ImageGalleryBottomModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image.id != widget.image.id) _loadDetails();
  }

  void _loadDetails() {
    _isImageOwner = null;
    context.read<EventImageDetailsBloc>().add(
      GetEventImageDetails(imageId: widget.image.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Keep the grabber and the gallery navigation outside the scrollable area.
    final available =
        media.size.height - media.viewPadding.vertical - kToolbarHeight - 40;
    return BlocListener<EventImageDetailsBloc, EventImageDetailsState>(
      listener: (context, state) {
        if (state is DeleteImageSuccess) {
          widget.onImageDeleted();
        }

        if (state is EventImageDetailsLoadSuccess) {
          setState(() {
            _isImageOwner = state.imageDetails?.isOwner;
          });
        }

        if (state is DownloadImageSuccess) {
          Toast.showSuccessToast(context, 'Téléchargement de la photo lancé.');
        }

        if (state is EventImageDetailsLoadFailure) {
          Toast.showErrorToast(context, state.errorMessage);
        }
      },
      child: GlassBottomModal(
        contentPadding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        maxContentHeight: available.clamp(0.0, media.size.height),
        child: SingleChildScrollView(
          primary: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeader(context),
              const SizedBox(height: 10),
              _buildMetaRow(context),
              const SizedBox(height: 10),
              _buildActions(context),
              const SizedBox(height: 10),
              _buildDetailsPanel(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsPanel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: scheme.onPrimary.withValues(alpha: 0.05),
        border: Border.all(
          color: scheme.onPrimary.withValues(alpha: 0.12),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BlocBuilder<EventImageDetailsBloc, EventImageDetailsState>(
          builder: (context, state) {
            if (state is EventImageDetailsLoadInProgress) {
              return const Center(child: CircularProgressIndicator());
            }

            if (state.imageDetails == null) {
              return Center(
                child: Text(
                  'Image non trouvée',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              );
            }

            return ImageGalleryDetails(
              imageDetails: state.imageDetails as EventImageDetails,
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final compact =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(350);

    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: scheme.secondary.withValues(alpha: 0.16),
            border: Border.all(
              color: scheme.secondary.withValues(alpha: 0.34),
              width: 1,
            ),
          ),
          child: Icon(Icons.photo_rounded, size: 18, color: scheme.secondary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            compact ? 'Détails' : 'Détails de la photo',
            semanticsLabel: 'Détails de la photo',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: scheme.onPrimary.withValues(alpha: 0.88)),
          ),
        ),
        if (_isImageOwner == false)
          IconButton(
            tooltip: ReportAction.photo.label,
            style: IconButton.styleFrom(minimumSize: const Size.square(48)),
            onPressed: () => ReportAction.photo.show(context, widget.image.id),
            icon: const Icon(Icons.flag_outlined, size: 18),
            color: scheme.onPrimary.withValues(alpha: .64),
          ),
        IconButton(
          tooltip: 'Fermer',
          onPressed: () => Navigator.of(context).maybePop(),
          style: IconButton.styleFrom(
            backgroundColor: scheme.onPrimary.withValues(alpha: 0.1),
            foregroundColor: scheme.onPrimary.withValues(alpha: 0.72),
          ),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }

  Widget _buildMetaRow(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: scheme.onPrimary.withValues(alpha: 0.06),
        border: Border.all(
          color: scheme.onPrimary.withValues(alpha: 0.12),
          width: 1,
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        runSpacing: 8,
        children: [
          _buildMetaItem(
            context,
            icon: Icons.straighten_rounded,
            text: '${widget.image.width}×${widget.image.height}',
          ),
          _buildMetaItem(
            context,
            icon: Icons.data_object_rounded,
            text: '${(widget.image.size / 1024).round()} Ko',
          ),
        ],
      ),
    );
  }

  Widget _buildMetaItem(
    BuildContext context, {
    required IconData icon,
    required String text,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: scheme.onPrimary.withValues(alpha: 0.6)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onPrimary.withValues(alpha: 0.7)),
          ),
        ),
      ],
    );
  }

  Widget _buildActions(BuildContext context) {
    final actions = <Widget>[
      _ActionButton(
        icon: Icons.share_rounded,
        label: 'Partager',
        onTap: _onShareImage,
      ),
      _ActionButton(
        icon: Icons.download_rounded,
        label: 'Télécharger',
        onTap: _onDownloadImage,
      ),
    ];

    if (_isImageOwner == true) {
      actions.add(
        _ActionButton(
          icon: Icons.delete_outline_rounded,
          label: 'Supprimer',
          destructive: true,
          onTap: _onDeleteImage,
        ),
      );
    }

    return Wrap(spacing: 8, runSpacing: 8, children: actions);
  }

  Future<String> _downloadImageToPath(String imagePath) async {
    final response = await get(Uri.parse(widget.image.url));
    final filePathAndName = path.join(
      imagePath,
      'hollybike-${widget.image.id}.jpg',
    );
    final file = File(filePathAndName);
    file.writeAsBytesSync(response.bodyBytes);

    return filePathAndName;
  }

  Future<void> _onShareImage() async {
    final directory = Directory.systemTemp;
    final imagePath = await _downloadImageToPath(directory.path);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(imagePath)],
        text: 'Partage de l\'image depuis Hollybike',
      ),
    );
  }

  void _onDownloadImage() {
    context.read<EventImageDetailsBloc>().add(
      DownloadImage(imageUrl: widget.image.url, imgId: widget.image.id),
    );
  }

  Future<void> _onDeleteImage() async {
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: 'Suppression de l\'image',
      message: 'Êtes-vous sûr de vouloir supprimer cette image ?',
      cancelLabel: 'Annuler',
      confirmLabel: 'Confirmer',
      destructiveConfirm: true,
    );

    if (confirmed == true && mounted) {
      context.read<EventImageDetailsBloc>().add(
        DeleteImage(imageId: widget.image.id),
      );
    }
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tone = destructive ? scheme.error : scheme.secondary;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: tone.withValues(alpha: 0.14),
          border: Border.all(color: tone.withValues(alpha: 0.34), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: tone),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tone,
                fontVariations: const [FontVariation.weight(700)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
