import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:material_ui/material_ui.dart';

class JourneyStats extends StatelessWidget {
  final MinimalJourney journey;

  const JourneyStats({super.key, required this.journey});
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (journey.totalDistance != null)
          _metricChip(
            context,
            icon: Icons.route_outlined,
            label: journey.distanceLabel,
          ),
        if (journey.totalElevationGain != null)
          _metricChip(
            context,
            icon: Icons.north_east_rounded,
            label: '${journey.totalElevationGain} m',
          ),
        if (journey.totalElevationLoss != null)
          _metricChip(
            context,
            icon: Icons.south_east_rounded,
            label: '${journey.totalElevationLoss} m',
          ),
        if (journey.minElevation != null)
          _metricChip(
            context,
            icon: Icons.vertical_align_bottom_rounded,
            label: '${journey.minElevation} m',
          ),
        if (journey.maxElevation != null)
          _metricChip(
            context,
            icon: Icons.terrain_rounded,
            label: '${journey.maxElevation} m',
          ),
        if (journey.readablePartialLocation != null)
          _metricChip(
            context,
            icon: Icons.location_on_outlined,
            label: journey.readablePartialLocation!,
          ),
      ],
    );
  }

  Widget _metricChip(
    BuildContext context, {
    required IconData icon,
    required String label,
  }) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: scheme.onPrimary.withValues(alpha: 0.08),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: scheme.onPrimary.withValues(alpha: 0.70)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: scheme.onPrimary.withValues(alpha: 0.85),
                fontSize: 11,
                fontVariations: const [FontVariation.weight(600)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
