/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../../../event/widgets/images/event_image_with_loader.dart';
import '../../type/event_image.dart';

class ImageGallery extends StatefulWidget {
  final ScrollController scrollController;
  final List<EventImage> images;
  final bool loading;
  final bool error;
  final Widget? Function(EventImage)? overlay;
  final void Function(EventImage) onImageTap;
  final void Function() onRefresh;
  final void Function() onLoadNextPage;
  final Widget emptyPlaceholder;
  final EdgeInsetsGeometry contentPadding;
  final String? errorMessage;
  final Set<int>? selectedImageIds;
  final void Function(EventImage)? onLongPress;

  const ImageGallery({
    super.key,
    required this.scrollController,
    required this.images,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onLoadNextPage,
    required this.onImageTap,
    required this.emptyPlaceholder,
    this.contentPadding = const EdgeInsets.all(4),
    this.overlay,
    this.errorMessage,
    this.selectedImageIds,
    this.onLongPress,
  });

  @override
  State<ImageGallery> createState() => _ImageGalleryState();
}

class _ImageGalleryState extends State<ImageGallery> {
  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScroll);
    widget.onRefresh();
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final columns = (MediaQuery.sizeOf(context).width / 152).floor().clamp(
      2,
      5,
    );
    if (widget.error) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: RideSpacing.inset),
            child: _StatusCard(
              icon: Icons.cloud_off_rounded,
              title: 'Impossible de charger les photos',
              subtitle: widget.errorMessage ?? 'Une erreur est survenue lors du chargement des images. Veuillez réessayer.',
              actionLabel: 'Réessayer',
              onAction: widget.onRefresh,
            ),
          ),
        ),
      );
    }

    if (widget.loading && widget.images.isEmpty) {
      return SliverPadding(
        padding: widget.contentPadding,
        sliver: SliverGrid(
          delegate: SliverChildBuilderDelegate((context, index) {
            final isTall = index.isEven;
            return _LoadingTile(isTall: isTall);
          }, childCount: 12),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.78,
          ),
        ),
      );
    }

    if (widget.images.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Align(
          alignment: const Alignment(0, -0.4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: RideSpacing.inset),
            child: widget.emptyPlaceholder,
          ),
        ),
      );
    }

    return SliverPadding(
      padding: widget.contentPadding,
      sliver: SliverMasonryGrid.count(
        crossAxisCount: columns,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childCount: widget.images.length,
        itemBuilder: (context, index) {
          final image = widget.images[index];

          final photo = EventImageWithLoader(
            key: ValueKey(image.id),
            image: image,
            isSelected: widget.selectedImageIds?.contains(image.id) ?? false,
            onTap: () => widget.onImageTap(image),
            onLongPress: widget.onLongPress != null
                ? () => widget.onLongPress!(image)
                : null,
          );
          final action = widget.overlay?.call(image);
          if (action == null) return photo;
          return Stack(
            children: [
              photo,
              Positioned(right: 6, bottom: 6, child: action),
            ],
          );
        },
      ),
    );
  }

  void _onScroll() {
    var nextPageTrigger =
        0.8 * widget.scrollController.position.maxScrollExtent;

    if (widget.scrollController.position.pixels > nextPageTrigger) {
      widget.onLoadNextPage();
    }
  }
}

class _StatusCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  const _StatusCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: RideSpacing.inset,
        vertical: RideSpacing.inset,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: scheme.primaryContainer.withValues(alpha: 0.52),
        border: Border.all(color: scheme.onPrimary.withValues(alpha: 0.12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: scheme.error, size: 26),
          const SizedBox(height: RideSpacing.gap),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 15,
              fontVariations: const [FontVariation.weight(680)],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.onPrimary.withValues(alpha: 0.72),
              fontSize: 13,
              fontVariations: const [FontVariation.weight(520)],
            ),
          ),
          const SizedBox(height: RideSpacing.inset),
          ElevatedButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _LoadingTile extends StatelessWidget {
  final bool isTall;

  const _LoadingTile({required this.isTall});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AspectRatio(
      aspectRatio: isTall ? 0.72 : 1.08,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: scheme.primaryContainer.withValues(alpha: 0.42),
          border: Border.all(color: scheme.onPrimary.withValues(alpha: 0.10)),
        ),
      ),
    );
  }
}
