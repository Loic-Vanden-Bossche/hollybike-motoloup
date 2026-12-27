import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/film/film_map.dart';
import 'package:hollybike/journey/film/film_path.dart';
import 'package:vector_tile/raw/raw_vector_tile.dart';

const _source = 'https://tiles.openfreemap.org/planet';
Uint8List _definition([String base = _source]) =>
    utf8.encode('{"tiles":["$base/test/{z}/{x}/{y}.pbf"]}');

// Use actual vector tile commands with a non-default extent. A tunnel, a
// hidden outline and an extrusion with no visible wall must be omitted.
Uint8List _tile() => createVectorTile(
  layers: [
    createVectorTileLayer(
      name: 'transportation',
      extent: 2048,
      version: 2,
      keys: ['class', 'brunnel'],
      values: [
        for (final value in ['primary', 'minor', 'tunnel', 'rail'])
          createVectorTileValue(stringValue: value),
      ],
      features: [
        for (final tags in [
          [0, 0],
          [0, 1],
          [0, 0, 1, 2],
          [0, 3],
        ])
          createVectorTileFeature(
            type: VectorTile_GeomType.LINESTRING,
            tags: tags,
            geometry: [9, 0, 2048, 10, 4096, 0],
          ),
      ],
    ),
    createVectorTileLayer(
      name: 'building',
      extent: 2048,
      version: 2,
      keys: ['render_height', 'render_min_height', 'hide_3d'],
      values: [
        createVectorTileValue(doubleValue: 14.5),
        createVectorTileValue(floatValue: 3),
        createVectorTileValue(boolValue: true),
        createVectorTileValue(stringValue: '1'),
      ],
      features: [
        for (final tags in [
          [0, 0, 1, 1],
          [0, 0, 2, 2],
          [0, 0, 2, 3],
          [0, 1, 1, 0],
        ])
          createVectorTileFeature(
            type: VectorTile_GeomType.POLYGON,
            tags: tags,
            geometry: [9, 2048, 2048, 26, 40, 0, 0, 40, 39, 0, 15],
          ),
      ],
    ),
  ],
).writeToBuffer();

Sample _point(double tileX, double at) =>
    (xy: Offset(tileX / 16384, 5890.5 / 16384), at: at);

void main() {
  final plan = [_point(8466.5, 0), _point(8484.5, 32000)];
  final rider = [_point(300.0, 0), _point(300.1, 4000)];
  final path = FilmPath([plan], [rider]);
  final bytes = _tile();

  test(
    'a long trip reduces overview zoom instead of dropping a stage',
    () async {
      final path = FilmPath([
        [_point(5100, 0), _point(5300, 500000)],
        [_point(8100, 0), _point(8200, 200000)],
      ], []);
      final addresses = <String>[];
      await loadFilmMap(path, (url) async {
        if (url == _source) return _definition();
        addresses.add(url);
        throw const FormatException();
      });
      int zoom(String address) => int.parse(Uri.parse(address).pathSegments[2]);
      final overview = addresses.where((a) => zoom(a) != 14);
      expect(overview.length, inInclusiveRange(1, 9));
      expect(addresses.length - overview.length, inInclusiveRange(2, 8));
      expect(addresses.toSet(), hasLength(addresses.length));
      expect(overview.map(zoom), everyElement(lessThan(11)));
    },
  );

  test(
    'only planned tiles are sent, with bounded parallelism and local geometry',
    () async {
      final urls = <String>[];
      int busy = 0, peak = 0;
      final map = await loadFilmMap(path, (url) async {
        urls.add(url);
        if (url == _source) return _definition();
        busy++;
        if (peak < busy) peak = busy;
        await Future<void>.delayed(Duration.zero);
        busy--;
        return bytes;
      });
      expect(urls.first, _source);
      expect(urls.toSet(), hasLength(urls.length));
      expect(peak, inInclusiveRange(1, 3));
      expect(
        urls.where((u) => u.contains('/14/')),
        unorderedEquals([
          '$_source/test/14/8466/5890.pbf',
          '$_source/test/14/8484/5890.pbf',
        ]),
      );
      expect(urls.where((u) => u.contains('/11/')), hasLength(3));
      expect(map!.roads, hasLength(3));
      expect(map.roads.every((r) => r.major), isTrue);
      expect(map.districts, hasLength(2));
      for (final (i, d) in map.districts.indexed) {
        expect(d.center, path.local(plan[i].xy));
        expect(d.roads.map((r) => r.major), [true, false]);
        expect(d.roads.first.points.first.dx, lessThan(d.center.dx));
        expect(d.roads.first.points.first.dy, d.center.dy);
        final building = d.buildings.single;
        expect(building.height, 14.5);
        expect(building.base, 3);
        expect(building.ring, hasLength(4));
        expect(building.ring, contains(d.center));
      }
    },
  );

  test(
    'a loop requests shared tiles once and extrudes each footprint once',
    () async {
      final loop = FilmPath([
        [plan.first, plan.last, plan.first],
      ], []);
      final urls = <String>[];
      final result = await loadFilmMap(loop, (url) async {
        urls.add(url);
        return url == _source ? _definition() : bytes;
      });
      expect(urls.where((u) => u.contains('/14/')), hasLength(1));
      expect(result!.districts, hasLength(2));
      expect(result.districts.expand((d) => d.buildings), hasLength(1));
    },
  );

  test(
    'a failed tile leaves its district in place and preserves its neighbour',
    () async {
      final result = await loadFilmMap(path, (url) async {
        if (url == _source) return _definition();
        if (url.contains('/8466/')) throw const FormatException();
        return url.contains('/11/') ? Uint8List.fromList([255]) : bytes;
      });
      expect(result!.roads, isEmpty);
      expect(result.districts.first.buildings, isEmpty);
      expect(result.districts.last.buildings, hasLength(1));
      expect(result.districts.last.center, path.focus(1));
    },
  );

  test(
    'no route, untrusted templates and network errors degrade to no map',
    () async {
      final calls = <String>[];
      Future<Uint8List> untrusted(String url) async {
        calls.add(url);
        return _definition('https://untrusted.invalid/planet');
      }

      expect(await loadFilmMap(FilmPath([], [rider]), untrusted), isNull);
      expect(calls, isEmpty);
      expect(await loadFilmMap(path, untrusted), isNull);
      expect(calls, [_source]);
      expect(
        await loadFilmMap(path, (_) async => throw const FormatException()),
        isNull,
      );
      expect(
        await loadFilmMap(
          path,
          (url) async => url == _source ? _definition() : Uint8List(1500001),
        ),
        isNull,
      );
    },
  );
}
