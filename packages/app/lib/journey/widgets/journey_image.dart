import 'package:hollybike/theme/holly_theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hollybike/shared/widgets/loading_placeholders/gradient_loading_placeholder.dart';
import 'package:material_ui/material_ui.dart';

class JourneyImage extends StatelessWidget {
  static const aspectRatio = 5 / 3;

  final String? imageKey;
  final String? imageUrl;
  final String? lightImageUrl;

  const JourneyImage({
    super.key,
    this.imageKey,
    this.imageUrl,
    this.lightImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final day = lightImageUrl;
    final useLight =
        Theme.of(context).brightness == Brightness.light &&
        day != null &&
        day.trim().isNotEmpty;
    final url = useLight ? day : imageUrl;
    if (url == null || url.trim().isEmpty) return const _MissingPreview();
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return CachedNetworkImage(
      // Reuse signed links across refreshes without mixing themes or journeys.
      key: ValueKey(imageKey ?? imageUrl),
      cacheKey: useLight && imageKey != null ? '$imageKey-light' : imageKey,
      useOldImageOnUrlChange: duration != Duration.zero,
      imageUrl: url,
      // Legacy previews arrive as flattened maps. Recolor only their pixels,
      // never the loading state, label, or shared network cache.
      imageBuilder: colors.isClub
          ? (_, provider) => ClubIllustration(
              child: Image(
                image: provider,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            )
          : null,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      fadeInDuration: duration,
      fadeOutDuration: duration,
      placeholder: (_, _) => const GradientLoadingPlaceholder(),
      errorWidget: (_, _, _) => useLight && imageUrl != day
          ? JourneyImage(imageKey: imageKey, imageUrl: imageUrl)
          : const _MissingPreview(),
    );
  }
}

/// No fabricated track when the journey has no preview or its link expired.
class _MissingPreview extends StatelessWidget {
  const _MissingPreview();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const label = 'Aperçu indisponible';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.secondary.withValues(alpha: .13),
              scheme.primaryContainer.withValues(alpha: .6),
            ],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, size) {
            final showLabel = size.maxWidth >= 180 && size.maxHeight >= 100;
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.map_outlined,
                    size: showLabel ? 32 : 20,
                    color: scheme.secondary,
                  ),
                  if (showLabel) ...[
                    const SizedBox(height: 8),
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onPrimaryContainer),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
