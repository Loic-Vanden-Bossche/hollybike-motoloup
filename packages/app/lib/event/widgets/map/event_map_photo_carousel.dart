/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/image/thumbnail.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:intl/intl.dart';

const double kCarouselCardHeight = 148.0;
// Leave room for the expanded cards and the control row in the native camera.
const double kCarouselTotalHeight = 250.0;

class EventMapPhotoCarousel extends StatefulWidget {
  final List<GeolocatedEventImage> images;
  final void Function(int index) onPageChanged;
  final int initialPage;
  final double height;

  const EventMapPhotoCarousel({
    super.key,
    required this.images,
    required this.onPageChanged,
    required this.initialPage,
    required this.height,
  });

  @override
  State<EventMapPhotoCarousel> createState() => _EventMapPhotoCarouselState();
}

class _EventMapPhotoCarouselState extends State<EventMapPhotoCarousel> {
  late final PageController _controller = PageController(
    initialPage: widget.initialPage,
    viewportFraction: widget.height < 80
        ? .25
        : widget.height < 120
        ? .42
        : .78,
    keepPage: false,
  );
  late int _currentPage = widget.initialPage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: PageView.builder(
        controller: _controller,
        itemCount: widget.images.length,
        onPageChanged: (index) {
          setState(() => _currentPage = index);
          widget.onPageChanged(index);
        },
        itemBuilder: (context, index) {
          final isActive = index == _currentPage;
          return AnimatedScale(
            scale: isActive ? 1 : .9,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: _CarouselCard(
                image: widget.images[index],
                isActive: isActive,
                showInfo: widget.height >= 80,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CarouselCard extends StatelessWidget {
  final GeolocatedEventImage image;
  final bool isActive;
  final bool showInfo;
  const _CarouselCard({
    required this.image,
    required this.isActive,
    required this.showInfo,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive
                ? scheme.secondary.withValues(alpha: 0.7)
                : scheme.onPrimary.withValues(alpha: 0.1),
            width: isActive ? 1.5 : 1.0,
          ),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: scheme.secondary.withValues(alpha: 0.18),
                    blurRadius: 14,
                    offset: const Offset(0, 3),
                  ),
                ]
              : const [],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _buildImage(scheme)),
            if (showInfo) _buildInfo(context, scheme),
          ],
        ),
      ),
    );
  }

  Widget _buildImage(ColorScheme scheme) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
      child: LayoutBuilder(
        builder: (context, constraints) => CachedNetworkImage(
          imageUrl: image.url,
          cacheKey: image.key,
          memCacheWidth: thumbnailWidth(
            width: image.width,
            height: image.height,
            box: constraints.biggest,
            pixelRatio: MediaQuery.devicePixelRatioOf(context),
          ),
          fit: BoxFit.cover,
          placeholder: (context, url) => Container(
            color: scheme.primaryContainer,
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.secondary,
              ),
            ),
          ),
          errorWidget: (context, url, error) => Container(
            color: scheme.secondaryContainer,
            child: Icon(
              Icons.broken_image_rounded,
              color: scheme.onSecondaryContainer,
              semanticLabel: 'Photo indisponible',
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfo(BuildContext context, ColorScheme scheme) {
    final location =
        image.position.placeName ??
        image.position.cityName ??
        image.position.stateName ??
        image.position.countryName;

    final dateText = image.takenDateTime != null
        ? DateFormat('d MMM yyyy', 'fr').format(image.takenDateTime!)
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 7),
      child: Row(
        children: [
          Icon(Icons.location_on_rounded, size: 12, color: scheme.secondary),
          const SizedBox(width: 3),
          Expanded(
            child: Text(
              location ?? 'Position inconnue',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: scheme.onPrimary.withValues(alpha: 0.8)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (dateText != null &&
              MediaQuery.textScalerOf(context).scale(10) <= 13) ...[
            const SizedBox(width: 6),
            Text(
              dateText,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onPrimary.withValues(alpha: 0.5),
                fontSize: 10,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
