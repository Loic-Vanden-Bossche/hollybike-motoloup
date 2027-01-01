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
    final day = lightImageUrl?.trim();
    final night = imageUrl?.trim();
    final useLight =
        day != null &&
        day.isNotEmpty &&
        (colors.brightness == Brightness.light ||
            night == null ||
            night.isEmpty);
    final url = useLight ? day : night;
    if (url == null || url.trim().isEmpty) return const _MissingPreview();
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return CachedNetworkImage(
      // Reuse signed links across refreshes without mixing themes or journeys.
      key: ValueKey((imageKey ?? url, useLight)),
      cacheKey: useLight && imageKey != null ? '$imageKey-light' : imageKey,
      useOldImageOnUrlChange: !colors.isClub && duration != Duration.zero,
      imageUrl: url,
      // Legacy previews arrive as flattened maps. Recolor only their pixels,
      // never the loading state, label, or shared network cache.
      imageBuilder: colors.isClub
          ? (_, provider) => _ClubPreview(
              sourceDark: !useLight,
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
      errorWidget: (_, _, _) {
        if (night == null ||
            day == null ||
            night == day ||
            night.isEmpty ||
            day.isEmpty) {
          return const _MissingPreview();
        }
        return JourneyImage(
          imageKey: imageKey,
          imageUrl: useLight ? night : null,
          lightImageUrl: useLight ? null : day,
        );
      },
    );
  }
}

/// Server previews are flattened rasters. Like previewMatrices on web, split
/// the saturated trail and finish from the quieter map before applying inks.
/// Clamping between passes keeps their masks disjoint, even on antialiased edges.
class _ClubPreview extends StatelessWidget {
  const _ClubPreview({required this.sourceDark, required this.child});
  final bool sourceDark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    const threshold = 64;
    final trail = 255 / ((sourceDark ? 140 : 105) - threshold);
    final finish = 255 / ((sourceDark ? 105 : 108) - threshold);
    // dart format off
    final masks = ColorFilter.matrix([
      -trail, trail, 0, 0, -threshold * trail,
      finish, -finish, 0, 0, -threshold * finish,
      if (sourceDark) ...[.2126, .7152, .0722, 0, 0]
      else ...[-.2126, -.7152, -.0722, 0, 255],
      0, 0, 0, 1, 0,
    ]);
    const balance = ColorFilter.matrix([
      1, 0, 0, 0, 0,
      0, 1, 0, 0, 0,
      -1, -1, 1, 0, 0,
      0, 0, 0, 1, 0,
    ]);
    List<double> row(double base, double accent, double action, double ink) =>
        [accent - base, action - base, ink - base, 0, 255 * base];
    final inks = ColorFilter.matrix([
      ...row(c.primary.r, c.secondary.r, c.copper.r, c.onPrimary.r),
      ...row(c.primary.g, c.secondary.g, c.copper.g, c.onPrimary.g),
      ...row(c.primary.b, c.secondary.b, c.copper.b, c.onPrimary.b),
      0, 0, 0, 1, 0,
    ]);
    // dart format on
    return ColorFiltered(
      colorFilter: inks,
      child: ColorFiltered(
        colorFilter: balance,
        child: ColorFiltered(colorFilter: masks, child: child),
      ),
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
