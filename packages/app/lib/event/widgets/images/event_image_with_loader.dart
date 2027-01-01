/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import '../../../image/thumbnail.dart';
import '../../../image/type/event_image.dart';
import '../../../shared/widgets/loading_placeholders/gradient_loading_placeholder.dart';

class EventImageWithLoader extends StatefulWidget {
  final EventImage image;
  final void Function()? onTap;
  final void Function()? onLongPress;
  final bool isSelected;

  const EventImageWithLoader({
    super.key,
    required this.image,
    required this.onTap,
    this.onLongPress,
    this.isSelected = false,
  });

  @override
  State<EventImageWithLoader> createState() => _EventImageWithLoaderState();
}

class _EventImageWithLoaderState extends State<EventImageWithLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    reverseDuration: const Duration(milliseconds: 150),
  );

  // Checkmark springs in with elastic bounce, snaps out quickly.
  late final Animation<double> _checkmarkScale = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );

  // Overlay fades smoothly without the elastic overshoot.
  late final Animation<double> _overlayOpacity = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeIn,
  );

  @override
  void initState() {
    super.initState();
    if (widget.isSelected) _controller.value = 1.0;
  }

  @override
  void didUpdateWidget(EventImageWithLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected == oldWidget.isSelected) return;
    if (MediaQuery.disableAnimationsOf(context) ||
        oldWidget.image.id != widget.image.id) {
      _controller.value = widget.isSelected ? 1 : 0;
    } else if (widget.isSelected) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return AnimatedScale(
      scale: widget.isSelected ? 0.93 : 1.0,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: AspectRatio(
        aspectRatio: widget.image.width > 0 && widget.image.height > 0
            ? widget.image.width / widget.image.height
            : 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            children: [
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) => Hero(
                    tag: 'event_image_${widget.image.id}',
                    child: CachedNetworkImage(
                      fadeInDuration: duration,
                      fadeOutDuration: duration,
                      cacheKey: widget.image.key,
                      imageUrl: widget.image.url,
                      memCacheWidth: thumbnailWidth(
                        width: widget.image.width,
                        height: widget.image.height,
                        box: constraints.biggest,
                        pixelRatio: MediaQuery.devicePixelRatioOf(context),
                      ),
                      fit: BoxFit.cover,
                      progressIndicatorBuilder:
                          (context, url, downloadProgress) {
                            final progress = _getProgress(
                              downloadProgress.downloaded,
                              widget.image.size,
                            );
                            return AnimatedOpacity(
                              duration: duration,
                              opacity: progress,
                              child: const GradientLoadingPlaceholder(),
                            );
                          },
                      errorWidget: (context, url, error) => Container(
                        color: scheme.primaryContainer.withValues(alpha: 0.58),
                        child: Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            size: 42,
                            color: scheme.secondary,
                            semanticLabel: 'Photo indisponible',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Subtle vignette gradient
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          (scheme.isClub ? scheme.onSecondary : Colors.black)
                              .withValues(alpha: .08),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Tap / long-press target
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: widget.onTap,
                    onLongPress: widget.onLongPress,
                    splashColor: scheme.onPrimary.withValues(alpha: 0.12),
                    highlightColor: scheme.onPrimary.withValues(alpha: 0.08),
                  ),
                ),
              ),
              // Selection overlay (fades in/out)
              Positioned.fill(
                child: IgnorePointer(
                  child: FadeTransition(
                    opacity: _overlayOpacity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.secondary.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ),
              // Border (animated between subtle and selected)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedContainer(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: widget.isSelected
                            ? scheme.secondary
                            : scheme.onPrimary.withValues(alpha: 0.10),
                        width: widget.isSelected ? 2.5 : 1,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              // Checkmark badge (springs in, snaps out)
              Positioned(
                top: 8,
                right: 8,
                child: ScaleTransition(
                  scale: _checkmarkScale,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.secondary,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      color: scheme.onSecondary,
                      size: 14,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double _getProgress(int downloaded, int total) {
    if (total <= 0) return 1;
    return (1 - downloaded / total).clamp(.2, 1);
  }
}
