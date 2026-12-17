import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/user_journey/screens/user_journey_map/user_journey_map_metric_building.dart';

void main() {
  const builder = JourneyTrackBuilder();
  final feature = {
    'type': 'Feature',
    'bbox': [5.8, 45.6, 5.9, 45.7],
    'geometry': {
      'type': 'LineString',
      'coordinates': [
        [5.8, 45.6],
        [5.8, 45.6],
        [5.9, 45.7],
      ],
    },
  };

  test('Le tracé simple est utilisable sans mesure', () {
    final track = builder.parse(jsonEncode(feature));
    expect(track.metrics, isEmpty);
    expect(jsonDecode(track.source), feature['geometry']);
    expect(track.coordinates, hasLength(3));
    expect(track.bounds.every((n) => n.isFinite), isTrue);
    expect(builder.baseGradient().last, '#3457D5');
  });

  test(
    'Le calcul isolé conserve les mesures par point et par segment',
    () async {
      final raw = jsonEncode({
        'type': 'FeatureCollection',
        'bbox': feature['bbox'],
        'features': [
          {
            ...feature,
            'properties': {
              'speed': [0, 3, 5],
              'dtSeconds': [2, 4],
              'name': 'Lac du Bourget',
            },
          },
        ],
      });
      final track = await compute(builder.parse, raw);
      expect(track.metrics, hasLength(2));
      final speed = track.metrics.firstWhere((m) => m.key == 'speed');
      expect(speed.chartCoordinateIndices, [0, 1, 2]);
      expect(speed.chartSpots.map((p) => p.x), [0, 2, 6]);
      expect(speed.chartSpots.map((p) => p.y), [0, 3, 5]);
      expect(speed.gradientExpression[3], 0);
      expect(speed.gradientExpression[5], greaterThan(0));
      expect(speed.gradientExpression[7], 1);
      expect(
        track.metrics
            .firstWhere((m) => m.key == 'dtSeconds')
            .chartCoordinateIndices,
        [1, 2],
      );
      expect(jsonDecode(track.source), feature['geometry']);
    },
  );

  test('Un tracé incomplet est refusé avant la création des calques', () {
    expect(
      () => builder.parse('{"type":"FeatureCollection","features":[]}'),
      throwsFormatException,
    );
  });
}
