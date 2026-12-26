import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/profile/widgets/journey_outlines.dart';
import 'package:material_ui/material_ui.dart';

/// The thumbnail is an illustration of the actual recording, not an embedded
/// map. Only this part of a card needs repainting when the outline arrives.
class JourneyThumbnail extends StatelessWidget {
  final JourneyOutlines? outlines;
  final int id;
  final String title;
  final VoidCallback onTap;

  const JourneyThumbnail({
    super.key,
    required this.outlines,
    required this.id,
    required this.title,
    required this.onTap,
  });

  Widget _placeholder(ColorScheme colors) => ColoredBox(
    color: colors.secondaryContainer,
    child: Icon(Icons.map_outlined, color: colors.secondary, size: 32),
  );

  Widget _map(ColorScheme colors) {
    final source = outlines;
    final placeholder = _placeholder(colors);
    if (source == null) return placeholder;
    Widget sketch(String? key) => ValueListenableBuilder<JourneyOutline?>(
      valueListenable: source.watch(id),
      builder: (_, shape, child) => shape == null
          ? child!
          : RoutePreview(lines: shape.lines, compact: true, cacheKey: key),
      child: placeholder,
    );
    final identity = source.identity(id);
    return identity == null
        ? sketch(null)
        : SavedPreview(
            identity: identity,
            placeholder: placeholder,
            builder: sketch,
          );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Tooltip(
      message: 'Voir sur la carte · $title',
      child: Semantics(
        button: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _map(colors),
              Positioned(
                right: 4,
                bottom: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: colors.primaryContainer.withValues(alpha: .93),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      Icons.open_in_full_rounded,
                      color: colors.onPrimary,
                      size: 13,
                    ),
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
