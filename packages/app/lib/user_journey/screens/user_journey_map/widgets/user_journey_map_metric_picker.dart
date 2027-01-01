part of '../journey_sketch.dart';

class _MetricPicker extends StatelessWidget {
  static const _primaryMetricKeys = <String>{
    'rawAltitude',
    'cumulativeElevationGainM',
    'cumulativeElevationLossM',
    'speed',
    'gForce',
  };

  final String? selectedMetricKey;
  final List<JourneyMetricLayer> metrics;
  final ValueChanged<String?> onChanged;

  const _MetricPicker({
    required this.selectedMetricKey,
    required this.metrics,
    required this.onChanged,
  });

  Widget _preview(JourneyMetricLayer? metric) => _MetricGraphPreview(
    colors: metric?.paletteColors ?? const [JourneyTrackBuilder.baseTraceColor],
    spots: metric?.chartSpots ?? const [],
  );

  Future<void> _choose(BuildContext context) async {
    // A single, scrollable picker keeps every layer reachable at large text
    // sizes. Returning an index distinguishes "base trace" from dismissal.
    final layers = <JourneyMetricLayer?>[
      null,
      ...metrics.where((metric) => _primaryMetricKeys.contains(metric.key)),
      ...metrics.where((metric) => !_primaryMetricKeys.contains(metric.key)),
    ];
    final choice = await showRideSheet<int>(
      context: context,
      builder: (sheet) => ListView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: layers.length + 1,
        itemBuilder: (_, row) {
          if (row == 0) {
            return const RideSheetHeader(
              title: 'Couche métrique',
              subtitle: 'Choisissez la mesure qui colore le tracé.',
              icon: Icons.insights_rounded,
            );
          }
          final metric = layers[row - 1];
          return RideSheetOption(
            title: metric?.label ?? 'Tracé de base',
            leading: _preview(metric),
            selected: selectedMetricKey == metric?.key,
            onTap: () => Navigator.pop(sheet, row - 1),
          );
        },
      ),
    );
    if (context.mounted && choice != null) onChanged(layers[choice]?.key);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = metrics
        .where((m) => m.key == selectedMetricKey)
        .firstOrNull;
    return Material(
      color: theme.colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _choose(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              spacing: 8,
              children: [
                _preview(current),
                Expanded(
                  child: Text(
                    current?.label ?? 'Tracé de base',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Icon(
                  Icons.expand_more_rounded,
                  color: theme.colorScheme.secondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricGraphPreview extends StatelessWidget {
  final List<int> colors;
  final List<FlSpot> spots;

  const _MetricGraphPreview({required this.colors, required this.spots});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = scheme.isClub && colors.length <= 1
        ? [scheme.secondary.toARGB32(), scheme.secondary.toARGB32()]
        : colors.isEmpty
        ? const [0xFFFFFFFF, 0xFFFFFFFF]
        : colors.length == 1
        ? [colors.first, colors.first]
        : colors;
    return SizedBox(
      width: 36,
      height: 18,
      child: CustomPaint(
        painter: _MetricGraphPreviewPainter(colors: palette, spots: spots),
      ),
    );
  }
}

class _MetricGraphPreviewPainter extends CustomPainter {
  final List<int> colors;
  final List<FlSpot> spots;

  const _MetricGraphPreviewPainter({required this.colors, required this.spots});

  @override
  void paint(Canvas canvas, ui.Size size) {
    final borderRadius = Radius.circular(size.height / 2);
    final clipPath = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, borderRadius));
    canvas.save();
    canvas.clipPath(clipPath);

    final backgroundPaint = Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.08);
    canvas.drawRect(Offset.zero & size, backgroundPaint);

    // Two samples per logical pixel suffice for a 36 dp sparkline. The full
    // chart and the map keep the original GPS samples.
    final previewSpots = spots.length < 2
        ? const [
            FlSpot(0, .4),
            FlSpot(.33, .6),
            FlSpot(.66, .45),
            FlSpot(1, .7),
          ]
        : spots.length <= 73
        ? spots
        : [for (var i = 0; i <= 72; i++) spots[i * (spots.length - 1) ~/ 72]];

    final minX = previewSpots.first.x;
    final maxX = previewSpots.last.x;
    final minY = previewSpots
        .map((spot) => spot.y)
        .reduce((value, element) => math.min(value, element));
    final maxY = previewSpots
        .map((spot) => spot.y)
        .reduce((value, element) => math.max(value, element));
    final xRange = maxX - minX == 0 ? 1.0 : maxX - minX;
    final yRange = maxY - minY == 0 ? 1.0 : maxY - minY;

    final path = Path();
    for (var index = 0; index < previewSpots.length; index++) {
      final spot = previewSpots[index];
      final dx = ((spot.x - minX) / xRange) * size.width;
      final dy =
          size.height - (((spot.y - minY) / yRange) * (size.height - 4)) - 2;
      if (index == 0) {
        path.moveTo(dx, dy);
      } else {
        path.lineTo(dx, dy);
      }
    }

    final strokePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: colors.map((color) => Color(color)).toList(),
      ).createShader(Offset.zero & size)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, strokePaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MetricGraphPreviewPainter oldDelegate) {
    return oldDelegate.colors != colors || oldDelegate.spots != spots;
  }
}
