import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';

import 'models/user_journey_metric_layer.dart';

typedef SketchTrack = ({
  List<List<List<double>>> lines,
  List<JourneyMetricLayer> metrics,
  List<(int, int)> gaps,
});

class JourneyTrackBuilder {
  const JourneyTrackBuilder({this.clubRamp});

  final List<int>? clubRamp;

  static const _defaultBucketColors = <int>[
    0xFF2DC4B2,
    0xFF3BB3C3,
    0xFF669EC4,
    0xFF8B88B6,
    0xFFA2719B,
    0xFFAA5E79,
    0xFFB44A57,
    0xFFD83A2E,
  ];
  static const _metricLabels = <String, String>{
    'speed': 'Vitesse',
    'accuracyM': 'Precision',
    'gpsSpeedMps': 'Vitesse GPS',
    'speedDeltaGpsMinusEkfMps': 'Ecart GPS-EKF',
    'ekfVxMps': 'EKF Vx',
    'ekfVyMps': 'EKF Vy',
    'ekfSpeedMps': 'Vitesse EKF',
    'headingDeg': 'Cap',
    'dtSeconds': 'Delta temps',
    'segmentDistanceM': 'Distance segment',
    'cumulativeDistanceM': 'Distance cumulee',
    'elevationDeltaM': 'Delta altitude',
    'cumulativeElevationGainM': 'Denivele positif',
    'cumulativeElevationLossM': 'Denivele negatif',
    'linearAccelerationMps2': 'Acceleration lineaire',
    'gForce': 'Force G',
    'jerkMps3': 'Jerk',
    'rawAltitude': 'Altitude',
    'rawLatitude': 'Latitude brute',
    'rawLongitude': 'Longitude brute',
    'smoothedLatitude': 'Latitude lissee',
    'smoothedLongitude': 'Longitude lissée',
  };
  static const baseTraceColor = 0xFF3457D5;

  // Keep separate GPX sections disconnected, even without a GeoJSON bbox.
  SketchTrack parse(String raw) {
    final lines = <List<List<double>>>[];
    final gaps = <(int, int)>[];
    Map<String, dynamic>? properties;
    void collect(Map<String, dynamic> item, [Map<String, dynamic>? data]) {
      switch (item['type']) {
        case 'FeatureCollection':
        case 'GeometryCollection':
          for (final part in (item['features'] ?? item['geometries']) as List) {
            collect(part as Map<String, dynamic>);
          }
        case 'Feature':
          final geometry = _asMap(item['geometry']);
          if (geometry != null) collect(geometry, _asMap(item['properties']));
        case 'MultiLineString':
          final times = data?['coordTimes'];
          final breaks = data?['breaks'];
          if (times is List && breaks is List) {
            for (final i in breaks.whereType<int>()) {
              if (i <= 0 || i >= times.length) continue;
              final start = DateTime.tryParse('${times[i - 1]}');
              final end = DateTime.tryParse('${times[i]}');
              if (start != null && end != null && end.isAfter(start)) {
                gaps.add((
                  start.millisecondsSinceEpoch,
                  end.millisecondsSinceEpoch,
                ));
              }
            }
          }
          for (final coordinates in item['coordinates'] as List) {
            collect({'type': 'LineString', 'coordinates': coordinates});
          }
        case 'LineString':
          final line = _parseCoordinates(item['coordinates']);
          if (line.length >= 2) {
            lines.add(line);
            properties = data;
          }
      }
    }

    collect(jsonDecode(raw) as Map<String, dynamic>);
    if (lines.isEmpty) throw const FormatException('Tracé incomplet');
    final data = properties;
    return (
      lines: lines,
      gaps: gaps,
      metrics: data != null && lines.length == 1
          ? _buildMetricLayers(lines.single, data)
          : <JourneyMetricLayer>[],
    );
  }

  List<JourneyMetricLayer> _buildMetricLayers(
    List<List<double>> coordinates,
    Map<String, dynamic> properties,
  ) {
    final timeValues = _buildTimeValues(properties, coordinates.length);

    final metrics = <JourneyMetricLayer>[];
    for (final entry in properties.entries) {
      final values = _parseNumericArray(entry.value);
      if (values == null) {
        continue;
      }

      final metric = _buildMetricLayer(
        key: entry.key,
        values: values,
        coordinates: coordinates,
        timeValues: timeValues,
      );

      if (metric != null) {
        metrics.add(metric);
      }
    }

    metrics.sort((a, b) => a.label.compareTo(b.label));
    return metrics;
  }

  JourneyMetricLayer? _buildMetricLayer({
    required String key,
    required List<double> values,
    required List<List<double>> coordinates,
    required List<double> timeValues,
  }) {
    final palette = clubRamp ?? _paletteForMetric(key);
    final segmentCount = coordinates.length - 1;
    if (segmentCount <= 0) {
      return null;
    }

    final supportsPointAlignedValues = values.length >= coordinates.length;
    final supportsSegmentAlignedValues = values.length >= segmentCount;

    if (!supportsPointAlignedValues && !supportsSegmentAlignedValues) {
      return null;
    }

    final segmentValues = <double>[];
    for (var index = 0; index < segmentCount; index++) {
      final valueIndex = supportsPointAlignedValues
          ? index + 1
          : math.min(index, values.length - 1);
      final value = values[valueIndex];
      if (value.isFinite) {
        segmentValues.add(value);
      }
    }

    if (segmentValues.isEmpty) {
      return null;
    }

    var minValue = segmentValues.first;
    var maxValue = segmentValues.first;
    for (final value in segmentValues.skip(1)) {
      if (value < minValue) {
        minValue = value;
      }
      if (value > maxValue) {
        maxValue = value;
      }
    }

    return JourneyMetricLayer(
      key: key,
      label: _metricLabels[key] ?? _prettifyMetricKey(key),
      minValue: minValue,
      maxValue: maxValue,
      chartSpots: _buildChartSpots(
        values: values,
        timeValues: timeValues,
        pointCount: coordinates.length,
        supportsPointAlignedValues: supportsPointAlignedValues,
      ),
      chartCoordinateIndices: _buildChartCoordinateIndices(
        values: values,
        timeValues: timeValues,
        pointCount: coordinates.length,
        supportsPointAlignedValues: supportsPointAlignedValues,
      ),
      chartMaxX: timeValues.isEmpty ? 0 : timeValues.last,
      segmentColors: [
        for (final value in segmentValues)
          _interpolatedMetricColor(value, minValue, maxValue, palette),
      ],
      paletteColors: palette,
    );
  }

  List<double> _buildTimeValues(
    Map<String, dynamic> properties,
    int pointCount,
  ) {
    final rawDtSeconds = _parseNumericArray(properties['dtSeconds']);
    if (rawDtSeconds == null || rawDtSeconds.isEmpty) {
      return List<double>.generate(pointCount, (index) => index.toDouble());
    }

    final times = <double>[0];
    var total = 0.0;
    final targetCount = math.max(1, pointCount - 1);
    for (var index = 0; index < targetCount; index++) {
      final dt = rawDtSeconds[math.min(index, rawDtSeconds.length - 1)];
      total += dt.isFinite ? math.max(0, dt) : 0;
      times.add(total);
    }

    while (times.length < pointCount) {
      times.add(times.isEmpty ? 0 : times.last);
    }

    return times;
  }

  int _interpolatedMetricColor(
    double value,
    double minValue,
    double maxValue,
    List<int> palette,
  ) {
    if (maxValue <= minValue) {
      return palette.first;
    }

    final normalized = ((value - minValue) / (maxValue - minValue)).clamp(
      0.0,
      1.0,
    );
    final scaled = normalized * (palette.length - 1);
    final lowerIndex = scaled.floor().clamp(0, palette.length - 1);
    final upperIndex = scaled.ceil().clamp(0, palette.length - 1);
    final t = scaled - lowerIndex;

    final lowerColor = palette[lowerIndex];
    final upperColor = palette[upperIndex];

    final lowerRed = (lowerColor >> 16) & 0xFF;
    final lowerGreen = (lowerColor >> 8) & 0xFF;
    final lowerBlue = lowerColor & 0xFF;

    final upperRed = (upperColor >> 16) & 0xFF;
    final upperGreen = (upperColor >> 8) & 0xFF;
    final upperBlue = upperColor & 0xFF;

    final red = (lowerRed + ((upperRed - lowerRed) * t)).round();
    final green = (lowerGreen + ((upperGreen - lowerGreen) * t)).round();
    final blue = (lowerBlue + ((upperBlue - lowerBlue) * t)).round();

    return 0xFF000000 | (red << 16) | (green << 8) | blue;
  }

  List<int> _paletteForMetric(String key) {
    switch (key) {
      case 'speed':
      case 'gpsSpeedMps':
      case 'ekfSpeedMps':
        return const [
          0xFF2DC4B2,
          0xFF3BB3C3,
          0xFF669EC4,
          0xFF8B88B6,
          0xFFA2719B,
          0xFFAA5E79,
          0xFFB44A57,
          0xFFD83A2E,
        ];
      case 'rawAltitude':
        return const [
          0xFF1B4332,
          0xFF2D6A4F,
          0xFF40916C,
          0xFF74C69D,
          0xFFB7E4C7,
          0xFFE9C46A,
          0xFFBC6C25,
          0xFFF8F9FA,
        ];
      case 'gForce':
        return const [
          0xFFFEF3C7,
          0xFFFDE68A,
          0xFFFBBF24,
          0xFFF59E0B,
          0xFFF97316,
          0xFFEF4444,
          0xFFDC2626,
          0xFF991B1B,
        ];
      case 'cumulativeElevationGainM':
        return const [
          0xFFE8F5E9,
          0xFFC8E6C9,
          0xFFA5D6A7,
          0xFF81C784,
          0xFF66BB6A,
          0xFF43A047,
          0xFF2E7D32,
          0xFF1B5E20,
        ];
      case 'cumulativeElevationLossM':
        return const [
          0xFFE3F2FD,
          0xFFBBDEFB,
          0xFF90CAF9,
          0xFF64B5F6,
          0xFF42A5F5,
          0xFF1E88E5,
          0xFF1565C0,
          0xFF0D47A1,
        ];
      case 'linearAccelerationMps2':
        return const [
          0xFFF3E8FF,
          0xFFE9D5FF,
          0xFFD8B4FE,
          0xFFC084FC,
          0xFFA855F7,
          0xFF9333EA,
          0xFF7E22CE,
          0xFF581C87,
        ];
      default:
        return _defaultBucketColors;
    }
  }

  List<FlSpot> _buildChartSpots({
    required List<double> values,
    required List<double> timeValues,
    required int pointCount,
    required bool supportsPointAlignedValues,
  }) {
    if (timeValues.isEmpty || pointCount <= 0) {
      return const [];
    }

    final spots = <FlSpot>[];
    final count = supportsPointAlignedValues
        ? math.min(pointCount, values.length)
        : math.min(pointCount - 1, values.length);

    for (var index = 0; index < count; index++) {
      final valueIndex = supportsPointAlignedValues
          ? index
          : math.min(index, values.length - 1);
      final xIndex = supportsPointAlignedValues
          ? index
          : math.min(index + 1, timeValues.length - 1);
      final value = values[valueIndex];
      if (!value.isFinite) {
        continue;
      }

      spots.add(FlSpot(timeValues[xIndex], value));
    }

    return spots;
  }

  List<int> _buildChartCoordinateIndices({
    required List<double> values,
    required List<double> timeValues,
    required int pointCount,
    required bool supportsPointAlignedValues,
  }) {
    if (timeValues.isEmpty || pointCount <= 0) {
      return const [];
    }

    final coordinateIndices = <int>[];
    final count = supportsPointAlignedValues
        ? math.min(pointCount, values.length)
        : math.min(pointCount - 1, values.length);

    for (var index = 0; index < count; index++) {
      final valueIndex = supportsPointAlignedValues
          ? index
          : math.min(index, values.length - 1);
      final xIndex = supportsPointAlignedValues
          ? index
          : math.min(index + 1, timeValues.length - 1);
      final value = values[valueIndex];
      if (!value.isFinite) {
        continue;
      }

      coordinateIndices.add(xIndex);
    }

    return coordinateIndices;
  }

  List<List<double>> _parseCoordinates(dynamic rawCoordinates) {
    if (rawCoordinates is! List) {
      return const [];
    }

    final coordinates = <List<double>>[];
    for (final coordinate in rawCoordinates) {
      if (coordinate is! List || coordinate.length < 2) {
        throw const FormatException('Position absente');
      }

      final longitude = _toDouble(coordinate[0]);
      final latitude = _toDouble(coordinate[1]);
      if (longitude == null ||
          latitude == null ||
          longitude.abs() > 180 ||
          latitude.abs() > 90) {
        throw const FormatException('Position invalide');
      }

      coordinates.add([longitude, latitude]);
    }
    return coordinates;
  }

  List<double>? _parseNumericArray(dynamic rawValues) {
    if (rawValues is! List || rawValues.length < 2) {
      return null;
    }

    final values = <double>[];
    for (final rawValue in rawValues) {
      final value = _toDouble(rawValue);
      if (value == null) {
        return null;
      }
      values.add(value);
    }

    return values;
  }

  double? _toDouble(dynamic value) {
    if (value is num && value.isFinite) {
      return value.toDouble();
    }

    return null;
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return null;
  }

  String _prettifyMetricKey(String key) {
    final buffer = StringBuffer();
    for (var index = 0; index < key.length; index++) {
      final char = key[index];
      final isUpperCase =
          char.toUpperCase() == char && char.toLowerCase() != char;
      if (index == 0) {
        buffer.write(char.toUpperCase());
        continue;
      }

      if (isUpperCase) {
        buffer.write(' ');
      }
      buffer.write(char);
    }

    return buffer.toString();
  }
}
