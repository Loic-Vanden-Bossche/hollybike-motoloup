import 'package:hollybike/theme/spacing.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

String elevationLabel(num meters) =>
    '${NumberFormat.decimalPattern('fr_FR').format(meters.round())} m';

/// Label each figure explicitly, including when a route has no elevation data.
class RouteFigures extends StatelessWidget {
  const RouteFigures({
    super.key,
    required this.distance,
    required this.gain,
    this.loss,
    this.planned = false,
  });
  final String? distance;
  final num? gain;
  final num? loss;
  final bool planned;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final figures = [
      if (distance != null)
        (planned ? 'Distance prévue' : 'Distance', distance!),
      if (gain != null)
        (planned ? 'Dénivelé positif' : 'Montée', elevationLabel(gain!)),
      if (loss != null) ('Descente', elevationLabel(loss!)),
    ];
    if (figures.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, size) {
        final scale = MediaQuery.textScalerOf(context);
        final stacked =
            size.maxWidth < figures.length * scale.scale(planned ? 123 : 79);
        return Flex(
          direction: stacked ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: stacked
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          spacing: RideSpacing.small,
          children: [
            for (final (label, value) in figures)
              Builder(
                builder: (context) {
                  final title = Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: scheme.onPrimaryContainer,
                    ),
                  );
                  final number = Text(
                    value,
                    style: TextStyle(
                      fontSize: stacked ? 15 : (planned ? 23 : 15),
                      color: scheme.onPrimary,
                      height: 1.2,
                      fontVariations: const [FontVariation.weight(740)],
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  );
                  if (stacked) {
                    return MergeSemantics(
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [title, number],
                      ),
                    );
                  }
                  return Expanded(
                    child: MergeSemantics(
                      child: Column(
                        crossAxisAlignment: planned
                            ? CrossAxisAlignment.start
                            : CrossAxisAlignment.center,
                        spacing: 3,
                        children: [title, number],
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}
