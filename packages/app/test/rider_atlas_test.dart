import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/profile/rider/atlas_paper.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/theme/holly_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Les couleurs de l’atlas suivent le club, en natif et en WebGL', () {
    for (final mode in Brightness.values) {
      final theme = HollyTheme.club(mode, const {
        'accent': '#8944cc',
        'action': '#bc4366',
      });
      final c = theme.colorScheme;
      final custom = AtlasPaper(c);
      final original = AtlasPaper(HollyTheme.club(mode, null).colorScheme);
      expect(original.toJson(), atlasInks[custom.day ? 'day' : 'night']);
      expect(custom, AtlasPaper(c));
      expect(custom, isNot(original));
      expect(custom.trail.toARGB32(), c.secondary.toARGB32());
      expect(custom.pin.toARGB32(), c.copper.toARGB32());
      expect(custom.tints, hasLength(5));
      expect(custom.visited, hasLength(5));
      final inks = jsonDecode(jsonEncode(custom));
      expect(inks['club']['accent'], inks['trail']);
      expect(inks['club']['action'], inks['pin']);
    }
  });

  test('La carte garde toutes les frontières, couleurs et légendes après filtrage', () async {
    final atlas = await RiderAtlas.build([
      {
        'id': 42,
        'lines': [
          [
            [5.91, 45.57],
            [5.92, 45.58],
          ],
        ],
      },
    ], 1);
    final filtered = atlas.only([42]);
    expect(filtered.departmentTones, same(atlas.departmentTones));
    expect(filtered.departmentPolygons, same(atlas.departmentPolygons));
    final tones = atlas.departmentTones;
    expect(tones.values.toSet(), {0, 1, 2, 3, 4});
    expect(tones, hasLength(101));
    expect(atlas.regions, isNot(contains('Mayotte')));
    expect(tones, contains('Mayotte'));

    final raw = await rootBundle.load('assets/ride_map/atlas.json.gz');
    final bytes = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
    final source =
        jsonDecode(utf8.decode(gzip.decode(bytes)))['departments'] as List;
    final rows = (jsonDecode(atlas.departmentPolygons) as List).cast<List>();
    expect(rows, hasLength(source.length));
    final labels = <String>{};
    final vertices = <(int, int), Set<String>>{};
    for (final (i, row) in rows.indexed) {
      final name = row.first as String;
      expect(row.take(2).toList(), source[i], reason: name);
      final shape = Path()..fillType = PathFillType.evenOdd;
      for (final List ring in row[1]) {
        var x = 0, y = 0;
        final points = <Offset>[];
        for (var k = 0; k < ring.length; k += 2) {
          x += ring[k] as int;
          y += ring[k + 1] as int;
          (vertices[(x, y)] ??= {}).add(name);
          points.add(Offset(x / 10000, y / 10000));
        }
        shape.addPolygon(points, true);
      }
      if (row.length == 3) {
        final point = Offset(row[2][0], row[2][1]);
        expect(shape.contains(point), isTrue, reason: name);
        expect(labels.add(name), isTrue, reason: name);
      }
    }
    expect(labels, unorderedEquals(tones.keys));
    // Check actual shared coordinates independently of the colouring algorithm.
    final neighbours = <(String, String)>{
      for (final names in vertices.values)
        if (names.length > 1)
          for (final a in names)
            for (final b in names)
              if (a.compareTo(b) < 0) (a, b),
    };
    expect(neighbours.length, greaterThan(230));
    for (final (a, b) in neighbours) {
      expect(tones[a], isNot(tones[b]), reason: '$a / $b');
    }
  });

  test('National geometry is shared across filters and keeps the full route and detail rings', () async {
    final atlas = await RiderAtlas.build([
      {
        'id': 42,
        'lines': [
          [
            [2.3, 48.8],
            [2.31, 48.81],
          ],
          [
            [6.05, 45.4],
            [6.06, 45.41],
          ],
        ],
      },
    ], 1);
    expect(atlas.overview.keys, unorderedEquals(atlas.regions.keys));
    expect(atlas.overview, isNotEmpty);
    expect(atlas.only([42]).overview, same(atlas.overview));
    expect(atlas.traces[42], hasLength(2));
    var total = 0, simplified = 0;
    for (final entry in atlas.regions.entries) {
      final rings = atlas.overview[entry.key]!;
      expect(rings.length, entry.value.length);
      for (final (index, ring) in rings.indexed) {
        final raw = entry.value[index];
        total += raw.length;
        simplified += ring.length;
        expect(ring.first, Offset(raw.first.$1, mercatorNorth(raw.first.$2)));
        expect(ring.last, Offset(raw.last.$1, mercatorNorth(raw.last.$2)));
      }
    }
    expect(simplified, lessThan(total));
  });
}
