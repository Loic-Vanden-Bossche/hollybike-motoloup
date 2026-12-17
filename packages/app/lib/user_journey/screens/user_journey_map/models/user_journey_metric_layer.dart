import 'package:fl_chart/fl_chart.dart';

class JourneyMetricLayer {
  final String key;
  final String label;
  final double minValue;
  final double maxValue;
  final List<int> paletteColors;
  final List<FlSpot> chartSpots;
  final List<int> chartCoordinateIndices;
  final double chartMaxX;
  final List<Object> gradientExpression;

  const JourneyMetricLayer({
    required this.key,
    required this.label,
    required this.minValue,
    required this.maxValue,
    required this.paletteColors,
    required this.chartSpots,
    required this.chartCoordinateIndices,
    required this.chartMaxX,
    required this.gradientExpression,
  });
}
