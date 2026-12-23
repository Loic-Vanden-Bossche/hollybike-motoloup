import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';

Location _point(num east, num north) => Location(east / 111195, north / 111195);

GuideRoute _route(List<Location> path, {List marks = const []}) {
  var at = 0.0;
  final points = <List<double>>[];
  for (final (i, p) in path.indexed) {
    if (i > 0) at += path[i - 1].distance(p);
    points.add([...p.coordinates, at]);
  }
  return GuideRoute.read({
    'points': points,
    'navigation': {'marks': marks},
  });
}

void main() {
  test(
    'a contrary heading cannot skip the end of a shared out-and-back road',
    () {
      final route = _route([_point(0, 0), _point(0, 500), _point(0, 0)]);
      final here = _point(0, 325);
      // Both 500 m segments intersect each search window.
      final out = route.nearest(here, near: 315, course: 180, window: 190);
      final back = route.nearest(here, near: 685, course: 0, window: 190);
      expect(out.at, closeTo(325, .1));
      expect(back.at, closeTo(675, .1));
      expect(route.nearest(here, course: 180).at, closeTo(675, .1));
    },
  );

  test('sparse and dense tracks enforce the same projection bounds', () {
    for (final step in [10, 1000]) {
      final route = _route([
        for (var y = 0; y <= 1000; y += step) _point(0, y),
      ]);
      for (final y in [100, 900]) {
        final match = route.nearest(_point(0, y), near: 500, window: 52);
        expect(match.at, closeTo(y < 500 ? 448 : 552, .1));
        expect(match.gap, closeTo(348, .1));
      }
    }
  });

  test('an exact retrace has a single U-turn at the waypoint, with or without a road name', () {
    final path = [
      for (var i = 0; i <= 40; i++) _point(0, 100 - (i - 20).abs() * 5),
    ];
    for (final named in [true, false]) {
      final route = _route(
        path,
        marks: [
          if (named) {'at': 100, 'road': 'D 5'},
        ],
      );
      expect(route.cues.map((m) => m.direction), [
        Direction.turnBack,
        Direction.finish,
      ]);
      final cue = route.cues.first;
      expect(cue.at, closeTo(100, .1));
      expect(cue.estimated, !named);
      expect(
        cue.spoken,
        named ? 'Demi-tour sur le tracé, D 5' : 'Demi-tour sur le tracé',
      );
    }
  });

  test('a smooth GPX switchback is located at the apex and keeps its side', () {
    for (final sign in [-1, 1]) {
      for (final radius in [12, 20, 40]) {
        final steps = (math.pi * radius / 5).ceil();
        final route = _route([
          _point(0, 0),
          for (var i = 0; i <= steps; i++)
            _point(
              sign * radius * (1 - math.cos(i * math.pi / steps)),
              100 + radius * math.sin(i * math.pi / steps),
            ),
          _point(sign * 2 * radius, 0),
        ]);
        expect(route.cues, hasLength(2));
        final cue = route.cues.first;
        expect(
          cue.direction,
          sign < 0 ? Direction.sharpLeft : Direction.sharpRight,
        );
        expect(cue.estimated, isTrue);
        expect(cue.at, closeTo(100 + math.pi * radius / 2, 6));
      }
    }
  });

  test('short GPX chicanes and successive right turns keep both cues', () {
    for (final end in [0, 200]) {
      final route = _route([
        _point(0, 0),
        _point(0, 100),
        _point(35, 100),
        _point(35, end),
      ]);
      expect(route.cues.map((m) => m.direction), [
        Direction.right,
        end == 0 ? Direction.right : Direction.left,
        Direction.finish,
      ]);
    }
  });

  test(
    'a 12 m staggered junction is two named turns, not two slight bends',
    () {
      final route = _route(
        [_point(0, 0), _point(0, 100), _point(12, 100), _point(12, 200)],
        marks: [
          {'at': 100, 'road': 'D 1'},
          {'at': 112, 'road': 'D 2'},
        ],
      );
      expect(route.cues.map((m) => m.spoken), [
        'Tournez à droite, D 1',
        'Tournez à gauche, D 2',
        'Arrivée',
      ]);
    },
  );

  test(
    'invalid junctions do not suppress a later roundabout or invent an exit',
    () {
      final route = _route(
        [_point(0, 0), _point(0, 100), _point(100, 100), _point(100, 0)],
        marks: [
          null,
          {'at': double.nan, 'road': 'Invalid'},
          {'at': 80, 'road': 1},
          {'at': 100, 'road': '', 'circle': true},
        ],
      );
      expect(route.cues.map((m) => m.spoken), [
        'Giratoire, suivez le tracé',
        'Arrivée',
      ]);
    },
  );

  test('invalid coordinates or zero-length geometry fail before matching', () {
    for (final row in [
      null,
      [5],
      [null, 46, 1],
      [5, double.nan, 1],
      [5, 45, 50],
      [6, 45, 0],
    ]) {
      expect(
        () => GuideRoute.read({
          'points': [
            [5, 45, 0],
            row,
          ],
        }),
        throwsFormatException,
      );
    }
  });
}
