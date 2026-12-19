import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/journey/type/journey.dart';
import 'package:hollybike/journey/widgets/journey_image.dart';
import 'package:hollybike/journey/widgets/journey_location.dart';

import 'journey_metrics.dart';

class JourneyLibraryCard extends StatelessWidget {
  final Journey journey;
  final void Function(Journey) onSelected;

  const JourneyLibraryCard({
    super.key,
    required this.journey,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final route = journey.toMinimalJourney();
    return Material(
      color: scheme.primaryContainer.withValues(alpha: .82),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.onPrimary.withValues(alpha: .10)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onSelected(journey),
        child: Padding(
          padding: const EdgeInsets.all(RideSpacing.inset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                journey.name,
                style: TextStyle(
                  color: scheme.onPrimary,
                  fontSize: 16,
                  height: 1.25,
                  fontVariations: const [FontVariation.weight(700)],
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final map = AspectRatio(
                    aspectRatio: JourneyImage.aspectRatio,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: JourneyImage(
                        imageKey: journey.previewImageKey,
                        imageUrl: journey.previewImage,
                        lightImageUrl: journey.previewImageLight,
                      ),
                    ),
                  );
                  final metrics = JourneyMetrics(journey: route);
                  if (constraints.maxWidth <
                      MediaQuery.textScalerOf(context).scale(12) * 21) {
                    return Column(
                      children: [map, const SizedBox(height: 12), metrics],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(flex: 2, child: metrics),
                      const SizedBox(width: 8),
                      Expanded(flex: 3, child: map),
                    ],
                  );
                },
              ),
              if (route.start != null || route.end != null) ...[
                const SizedBox(height: 12),
                JourneyLocation(journey: route),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
