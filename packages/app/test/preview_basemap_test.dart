import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_tile/raw/raw_vector_tile.dart';

const PreviewLines route = [
  [
    [6.05, 45.1],
    [6.24, 45.27],
    [6.26, 45.09],
    [6.05, 45.1],
  ],
];
const size = Size(340, 208);

Uint8List source(String host) =>
    utf8.encode('{"tiles":["https://$host/planet/test/{z}/{x}/{y}.pbf"]}');

Uint8List tile() => createVectorTile(
  layers: [
    createVectorTileLayer(
      name: 'place',
      extent: 4096,
      version: 2,
      keys: ['class', 'name:fr'],
      values: [
        createVectorTileValue(stringValue: 'town'),
        createVectorTileValue(stringValue: 'Ville de test'),
      ],
      features: [
        createVectorTileFeature(
          type: VectorTile_GeomType.POINT,
          tags: [0, 0, 1, 1],
          geometry: [9, 4096, 4096],
        ),
      ],
    ),
    createVectorTileLayer(
      name: 'transportation',
      extent: 4096,
      version: 2,
      keys: ['class'],
      values: [createVectorTileValue(stringValue: 'primary')],
      features: [
        createVectorTileFeature(
          type: VectorTile_GeomType.LINESTRING,
          tags: [0, 0],
          geometry: [9, 0, 0, 10, 8192, 8192],
        ),
      ],
    ),
  ],
).writeToBuffer();

void main() {
  test(
    'Preview keeps disconnected legs, fits the plan and crosses the date line',
    () {
      final frame = PreviewFrame(
        [
          [
            [179.9, 45],
            [-179.9, 45],
            [double.nan, 0],
            [-179.9, 45.1],
            [-179.7, 45.2],
          ],
          [
            [181, 20],
            [0, 0],
          ],
        ],
        size,
        plan: const [
          [
            [179.8, 45.1],
            [179.8, 45.3],
          ],
        ],
      );
      expect(frame.trace, hasLength(2));
      expect(frame.planned, hasLength(1));
      expect(frame.trace.first.first.dx, lessThan(frame.trace.first.last.dx));
      expect(frame.metersPerPixel, inInclusiveRange(150, 300));
      final vertices = [...frame.trace, ...frame.planned].expand((l) => l);
      for (final pt in vertices) {
        expect((Offset.zero & size).contains(pt), isTrue);
        expect(frame.tiles.any((t) => t.$2.contains(pt)), isTrue);
      }
      expect(frame.keys.length, lessThanOrEqualTo(4));
      expect(frame.keys.any((t) => t.x == 0), isTrue);
      expect(frame.keys.any((t) => t.x == (1 << t.z) - 1), isTrue);
      expect(
        PreviewFrame(const [
          [
            [2, 3],
            [2, 3],
          ],
        ], size).keys,
        isEmpty,
      );
    },
  );

  test(
    'One bounded, deduplicated batch per viewport, reused after decoding',
    () async {
      final calls = <Uri>[];
      final bytes = tile();
      int active = 0, high = 0;
      final cache = PreviewTiles(
        fetch: (url, limit) async {
          calls.add(url);
          if (url.path == '/planet') return source(url.host);
          if (++active > high) high = active;
          await Future<void>.delayed(Duration.zero);
          active--;
          return bytes;
        },
      );
      await Future.wait([cache.warm(route, size), cache.warm(route, size)]);
      await cache.warm(route, size);
      expect(calls.first.toString(), 'https://tiles.openfreemap.org/planet');
      expect(calls.length, 1 + PreviewFrame(route, size).keys.length);
      expect(calls.toSet(), hasLength(calls.length));
      expect(high, inInclusiveRange(1, 2));
      for (final tile in calls.skip(1)) {
        expect(
          tile.toString(),
          matches(
            RegExp(
              r'^https://tiles\.openfreemap\.org/planet/test/\d+/\d+/\d+\.pbf$',
            ),
          ),
        );
      }
    },
  );

  testWidgets('Untrusted tile template never leaks the requested area', (
    tester,
  ) async {
    final urls = <Uri>[];
    final unavailable = PreviewTiles(
      fetch: (url, limit) async {
        urls.add(url);
        return source('untrusted.invalid');
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: RoutePreview(lines: route, tiles: unavailable),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(urls.map((u) => u.toString()), [
      'https://tiles.openfreemap.org/planet',
    ]);
    expect(find.byType(RoutePreview), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
