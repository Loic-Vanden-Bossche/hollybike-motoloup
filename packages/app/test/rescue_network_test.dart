import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/offline/rescue/network.dart';
import 'package:hollybike/offline/rescue/road_graph.dart';

const start = Location(6.011, 45.012);
const crossing = Location(6.013, 45.012);
const end = Location(6.015, 45.012);
const detour = Location(6.013, 45.014);
const oppositeBank = Location(6.011, 45.0116);

GuideRoute plan([String activity = 'moto']) => GuideRoute.read({
  'points': [
    [...start.coordinates, 0],
    [...crossing.coordinates, 158],
    [...end.coordinates, 316],
  ],
  'activity': activity,
});

Map<String, dynamic> roads({
  Map<String, dynamic> tags = const {},
  bool restrict = false,
  bool bypass = true,
}) {
  final points = [
    start,
    crossing,
    end,
    detour,
    oppositeBank,
    const Location(6.016, 45.0116),
  ];
  Map way(int id, List<int> nodes, [Map<String, dynamic> attrs = const {}]) => {
    'type': 'way',
    'id': id,
    'nodes': nodes,
    'tags': {'highway': 'residential', 'name': 'Rue $id', ...attrs},
  };
  return {
    'elements': [
      for (final (i, p) in points.indexed)
        {'type': 'node', 'id': i, 'lon': p.x, 'lat': p.y},
      way(10, [0, 1], tags),
      way(11, [1, 2]),
      if (bypass) way(12, [1, 3, 2]),
      way(13, [4, 5]),
      if (restrict)
        {
          'type': 'relation',
          'id': 21,
          'tags': {
            'type': 'restriction',
            'restriction': 'no_left_turn',
            'except': 'bicycle',
          },
          'members': [
            {'role': 'from', 'type': 'way', 'ref': 10},
            {'role': 'to', 'type': 'way', 'ref': 11},
            {'role': 'via', 'type': 'node', 'ref': 1},
          ],
        },
    ],
  };
}

void main() {
  test('direction, conditional access, gates and bicycle exceptions', () {
    final graph = RoadGraph()
      ..add(
        compactRoads(roads(tags: {'oneway': 'yes', 'oneway:bicycle': 'no'})),
      );
    expect(graph.route(end, start, plan(), {}), isNull);
    expect(graph.route(start, end, plan(), {}), isNotNull);
    expect(graph.route(end, start, plan('road'), {}), isNotNull);
    final closed = RoadGraph()
      ..add(
        compactRoads(roads(tags: {'motor_vehicle:conditional': 'no @ (Feb)'})),
      );
    expect(closed.route(start, end, plan(), {}), isNull);
    final data = roads();
    data['elements'][1]['tags'] = {'barrier': 'gate', 'access': 'private'};
    expect(
      (RoadGraph()..add(compactRoads(data))).route(start, end, plan(), {}),
      isNull,
    );
  });
  test('do not cross a river, a banned turn or a personal restriction', () {
    final graph = RoadGraph()..add(compactRoads(roads(restrict: true)));
    final motorcycle = graph.route(start, end, plan(), {})!;
    final cycle = graph.route(start, end, plan('gravel'), {})!;
    expect(motorcycle.meters, greaterThan(cycle.meters + 200));
    expect(motorcycle.guide(plan()).cues.last.direction, Direction.merge);
    expect(motorcycle.guide(plan()).cues.first.road, 'Rue 12');
    expect(graph.route(start, oppositeBank, plan(), {}), isNull);
    expect(graph.route(start, end, plan(), {'12/1/3'}), isNull);
    expect(
      graph.route(start, end, plan('gravel'), {'11/1/2'})!.meters,
      motorcycle.meters,
    );
    expect(graph.intersections.length, 1);
  });
  test('a closure follows the actual intersections and can be undone', () {
    final data = roads();
    data['elements'].addAll([
      {'type': 'node', 'id': 6, 'lon': 6.016, 'lat': 45.013},
      {
        'type': 'way',
        'id': 14,
        'nodes': [2, 6],
        'tags': {'highway': 'residential'},
      },
    ]);
    final graph = RoadGraph()..add(compactRoads(data));
    final section = graph.sections(plan(), 0).single;
    expect(section.keys, {'11/1/2'});
    final bypass = graph.route(start, end, plan(), section.keys)!;
    expect(bypass.path.any((p) => p.distance(detour) < .01), isTrue);
    expect(
      graph.route(start, end, plan(), {})!.meters,
      lessThan(bypass.meters),
    );
    expect(
      graph.route(start, end, plan(), {...section.keys, '12/1/3'}),
      isNull,
    );
  });
  test('unknown mandatory turns never unlock an alternative exit', () {
    final data = roads(restrict: true);
    final relation = data['elements'].last;
    relation['tags']['restriction'] = 'only_right_turn';
    relation['members'][2]['type'] = 'way';
    relation['members'][2]['ref'] = 12;
    final graph = RoadGraph()..add(compactRoads(data));
    expect(graph.route(start, end, plan(), {}), isNull);
    expect(graph.route(start, end, plan('road'), {}), isNotNull);
    expect(graph.route(end, start, plan(), {}), isNotNull);
  });
  test('paved cycleway, gravel track and road do not borrow motor access', () {
    final cycleway = RoadGraph()
      ..add(compactRoads(roads(tags: {'highway': 'cycleway'})));
    expect(cycleway.route(start, end, plan(), {}), isNull);
    expect(cycleway.route(start, end, plan('leisure'), {}), isNotNull);
    final track = RoadGraph()
      ..add(
        compactRoads(roads(tags: {'highway': 'track', 'surface': 'gravel'})),
      );
    expect(track.route(start, end, plan('road'), {}), isNull);
    expect(track.route(start, end, plan('gravel'), {}), isNotNull);
    expect(track.route(start, end, plan('mtb'), {}), isNotNull);
  });
  test(
    'a failed replacement keeps the exact previous copy and journal',
    () async {
      final folder = await Directory.systemTemp.createTemp('hollybike-rescue-');
      addTearDown(() => folder.delete(recursive: true));
      final pack = Pack(folder, {});
      final journal = File('${folder.path}/gps-log')..writeAsStringSync('kept');
      final area = RescueArea([(name: 'Tour', route: plan())], []);
      var fillDisk = false, downloaded = false, cancelled = false;
      Future<NetworkInfo> download() => RescueNetwork.download(
        pack,
        area,
        500,
        (path, [body]) async {
          expect(path, '/offline/network');
          expect(
            (body as Map).keys,
            unorderedEquals(['north', 'east', 'south', 'west']),
          );
          downloaded = true;
          return roads();
        },
        free: () async => fillDisk && downloaded ? 0 : 50000000,
        current: () => !cancelled || !downloaded,
        progress: (_, _) {},
      );
      final first = await download();
      expect(first.version, 1);
      expect(
        (await RescueNetwork.open(pack))!.roads.route(start, end, plan(), {}),
        isNotNull,
      );
      final before = await RescueNetwork.file(pack).readAsBytes();
      fillDisk = true;
      downloaded = false;
      await expectLater(download(), throwsA(isA<FileSystemException>()));
      expect(downloaded, isTrue);
      fillDisk = false;
      downloaded = false;
      cancelled = true;
      await expectLater(download(), throwsStateError);
      expect(
        await File('${RescueNetwork.file(pack).path}.part').exists(),
        isFalse,
      );
      expect(await RescueNetwork.file(pack).readAsBytes(), before);
      expect((await NetworkInfo.read(pack))?.version, 1);
      expect(await journal.readAsString(), 'kept');
      await RescueNetwork.remove(pack);
      expect(await RescueNetwork.open(pack), isNull);
      expect(await journal.readAsString(), 'kept');
    },
  );
  const sample = String.fromEnvironment('HOLLYBIKE_TEST_NETWORK');
  if (sample.isNotEmpty) {
    test('Villard-Notre-Dame · D219 · offline routing benchmark', () async {
      final data = jsonDecode(await File(sample).readAsString());
      final timer = Stopwatch()..start();
      final compact = compactRoads(data);
      final graph = RoadGraph()..add(compact);
      final build = timer.elapsedMilliseconds;
      final path = graph.route(
        const Location(6.0436891, 45.019521),
        const Location(6.0423093, 45.0318572),
        plan(),
        {},
      )!;
      final compute = timer.elapsedMilliseconds - build;
      expect(path.path.length, greaterThan(350));
      expect(path.meters, greaterThan(2000));
      // ignore: avoid_print
      print(
        'D219 · ${graph.count} segments · ${gzip.encode(utf8.encode(jsonEncode(compact))).length} bytes · build ${build}ms · ${path.meters.round()} m in ${compute}ms',
      );
    });
  }
}
