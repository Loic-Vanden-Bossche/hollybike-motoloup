import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/utils/replay_track.dart';

void main() {
  String track(
    List<List<num>> coords, [
    Map<String, Object> properties = const {},
  ]) => jsonEncode({
    'type': 'FeatureCollection',
    'features': [
      {
        'type': 'Feature',
        'geometry': {
          'type': 'Point',
          'coordinates': [0, 0],
        },
      },
      {
        'type': 'Feature',
        'properties': properties,
        'geometry': {'type': 'LineString', 'coordinates': coords},
      },
    ],
  });
  test(
    'Tracks are sampled by distance, with speed in km/h and slope in percent',
    () async {
      final source = track(
        [
          [0, 0, 100],
          [0, .001, 101],
          [0, .01, 110],
        ],
        {
          'speed': [0, 1, 10],
          'dtSeconds': [5, 30],
          'gpsSpeedMps': [null, 2, 3],
          'coordTimes': ['ignored'],
        },
      );
      final result = jsonDecode(await compute(prepareReplay, source));
      expect(result['points'].last[2], closeTo(1111.95, .1));
      final metrics = result['metrics'] as List;
      expect(metrics.map((m) => m['label']), [
        'Altitude',
        'Vitesse',
        'Pente',
        'Intervalle',
      ]);
      expect(metrics[0]['values'][120], closeTo(105, 1e-6));
      expect(metrics[1]['values'][120], closeTo(18, 1e-6));
      expect(metrics[2]['values'][120], closeTo(.9, .01));
      expect(metrics[3]['values'].last, 30);
      expect(metrics[3]['values'], hasLength(241));
    },
  );
  test('A route without telemetry stays playable without fabricated data', () {
    final json = jsonDecode(
      prepareReplay(
        track([
          [5, 45],
          [5, 45],
          [6, 46],
        ]),
      ),
    );
    expect(json['points'], hasLength(2));
    expect(json['metrics'], isEmpty);
  });
  test(
    'Duplicate stops keep their latest fix, including negative elevation',
    () {
      final json = jsonDecode(
        prepareReplay(
          track(
            [
              [5, 45],
              [5, 45],
              [6, 46],
            ],
            {
              'rawAltitude': [10, -3, 45],
              'speed': [3, 0, 17],
            },
          ),
        ),
      );
      expect(json['metrics'][0]['values'].first, -3);
      expect(json['metrics'][1]['values'].first, 0);
    },
  );
  test('Empty and unsupported geometries use fallback', () {
    for (final source in [
      track([]),
      track([
        [0, 0],
        [0, 0],
      ]),
      track([
        [181, 2],
        [182, 3],
      ]),
      '{"type":"Polygon"}',
    ]) {
      expect(() => prepareReplay(source), throwsFormatException);
    }
  });
  test('Long recordings have a bounded geometry with exact endpoints', () {
    final json = jsonDecode(
      prepareReplay(track(List.generate(100000, (i) => [i * .00001, 45]))),
    );
    expect(json['points'], hasLength(16000));
    expect(json['points'].first.first, 0);
    expect(json['points'].last.first, closeTo(.99999, 1e-7));
    expect(json['points'].last.last, closeTo(78626, 5));
  });
}
