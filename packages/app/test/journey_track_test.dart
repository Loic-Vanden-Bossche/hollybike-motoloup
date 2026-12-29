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
    expect(track.lines.single, (feature['geometry'] as Map)['coordinates']);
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
      expect(speed.segmentColors, [
        speed.paletteColors.first,
        speed.paletteColors.last,
      ]);
      expect(
        track.metrics
            .firstWhere((m) => m.key == 'dtSeconds')
            .chartCoordinateIndices,
        [1, 2],
      );
    },
  );

  test('Les sections disjointes restent séparées sans bbox', () {
    final lines = [
      [
        [5.8, 45.6],
        [5.9, 45.7],
      ],
      [
        [6.0, 45.9],
        [6.1, 45.8],
      ],
    ];
    final track = builder.parse(
      jsonEncode({
        'type': 'GeometryCollection',
        'geometries': [
          {
            'type': 'Point',
            'coordinates': [5, 46],
          },
          {'type': 'MultiLineString', 'coordinates': lines},
        ],
      }),
    );
    expect(track.lines, lines);
    expect(track.metrics, isEmpty);
  });

  test('La carte du carnet garde les heures avant et après une coupure', () {
    final track = builder.parse(
      jsonEncode({
        'type': 'Feature',
        'properties': {
          'breaks': [2],
          'coordTimes': [
            '2026-03-16T19:11:20Z',
            '2026-03-16T19:11:22Z',
            '2026-03-16T19:23:22Z',
            '2026-03-16T19:23:24Z',
          ],
        },
        'geometry': {
          'type': 'MultiLineString',
          'coordinates': [
            [
              [5.8, 45.6],
              [5.9, 45.7],
            ],
            [
              [6.0, 45.9],
              [6.1, 45.8],
            ],
          ],
        },
      }),
    );
    expect(track.lines, hasLength(2));
    expect(
      track.gaps.single.$2 - track.gaps.single.$1,
      const Duration(minutes: 12).inMilliseconds,
    );
  });

  test('Un tracé incomplet est refusé avant la création des calques', () {
    expect(
      () => builder.parse('{"type":"FeatureCollection","features":[]}'),
      throwsFormatException,
    );
  });
}
