import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/film/film_path.dart';

Sample point(num lon, num at, {num lat = 45}) =>
    (xy: world(lon, lat), at: at.toDouble());

void main() {
  final route = [point(5, 0), point(5.04, 4000)];

  test(
    'film camera damps GPS wiggles and heights, with deterministic seeks',
    () {
      final bends = [
        for (var i = 0; i <= 200; i++)
          point(5 + i * .0002, i * 20, lat: i.isEven ? 45.0002 : 44.9998),
      ];
      final path = FilmPath([bends], []);
      final pose = path.cameraPose(.5, (p) => p.dy);
      expect(path.focus(.5).dy.abs(), greaterThan(.005));
      expect(pose.center.dy.abs(), lessThan(.001));
      expect(pose.height.abs(), lessThan(.001));
      expect(path.cameraFocus(0), path.focus(0));
      expect(path.cameraFocus(1), path.focus(1));
      path.cameraFocus(.9);
      expect(path.cameraFocus(.5), pose.center);
    },
  );

  test('a distant stage change pulls back on both sides of the cut', () {
    final path = FilmPath([
      route,
      [point(6, 0), point(6.04, 4000)],
    ], []);
    expect(path.cameraPose(.5, null).follow, 0);
    expect(path.cameraPose(.50001, null).follow, lessThan(.001));
    expect(path.cameraPose(.75, null).follow, 1);
  });

  test('six riders on the same road keep their own start and pace', () {
    const delays = [0, -42, 34, -79, 68, 96];
    const start = 1784359800000;
    final riders = [
      for (final (i, delay) in delays.indexed)
        [
          for (var j = 0; j <= 40; j++)
            point(5 + .001 * j, start + delay * 1000 + (15000 + i * 100) * j),
        ],
    ];
    final path = FilmPath([route], riders);
    for (final p in [.25, .6, .8, .25]) {
      final positions = <Offset>{};
      for (final (i, rider) in riders.indexed) {
        final position = path.riderAt(rider, p)!;
        final progress = (p * 600 - delays[i]) / (600 + i * 4);
        expect((position - path.focus(progress)).distance, lessThan(1e-8));
        positions.add(position);
      }
      expect(positions, hasLength(6));
    }
    expect(path.riderAt(riders.last, 0), isNull);
    expect(path.riderAt(riders[3], 1), isNull);
  });

  test(
    'the clock belongs to its stage, excluding reverse and unrelated tracks',
    () {
      final back = [point(5.04, 0), point(5, 4000)];
      final outbound = [point(5, 1000), point(5.04, 101000)];
      final later = [point(5, 21000), point(5.04, 121000)];
      final home = [point(5.04, 301000), point(5, 401000)];
      final together = [point(5.04, 311000), point(5, 411000)];
      final path = FilmPath([route, back], [home, outbound, later, together]);
      expect(
        (path.riderAt(later, .25)! - path.focus(.15)).distance,
        lessThan(1e-8),
      );
      expect(
        (path.riderAt(together, .75)! - path.focus(.70)).distance,
        lessThan(1e-8),
      );
      expect(path.riderAt(outbound, .75), isNull);
      expect(path.riderAt(home, .25), isNull);
    },
  );

  test('neither the stage clock nor rider positions bridge GPS outages', () {
    final clock = [
      point(5, 0),
      point(5.01, 100000),
      point(5.02, 400000),
      point(5.03, 500000),
      point(5.04, 600000),
    ];
    final rider = [
      point(5, 10000),
      point(5.01, 110000),
      point(5.02, 210000),
      point(5.03, 520000),
      point(5.04, 620000),
    ];
    final path = FilmPath([route], [clock, rider]);
    expect(path.riderAt(rider, .125), isNotNull);
    expect(path.riderAt(clock, .375), isNull);
    expect(path.riderAt(rider, .375), isNull);
    expect(path.riderAt(rider, .625), isNull);
    expect(path.riderAt(clock, .625), isNotNull);
  });

  test('riders share route progress despite staggered clocks and stops', () {
    final early = [
      point(5, 0),
      point(5.03, 10000),
      point(5.03, 140000),
      point(5.04, 150000),
    ];
    final late = [
      for (var i = 0; i <= 40; i++)
        point(5 + i * .001, 3600000 + i * 1200, lat: 45.0002),
    ];
    final path = FilmPath([route], [early, late]);
    // Include a seek back through the same footage and both end points.
    for (final p in [0.0, .1, .6, .75, .9, .25, 1.0]) {
      final lead = path.focus(p);
      expect((path.riderAt(early, p)! - lead).distance, lessThan(1e-8));
      final side = path.riderAt(late, p)!;
      expect(side.dx, closeTo(lead.dx, 1e-8));
      expect(side.dy, lessThan(lead.dy));
    }
  });

  test('partial tracks and GPS outages are never extrapolated', () {
    final line = [
      point(5.01, 0),
      point(5.02, 10000),
      point(5.03, 400000),
      point(5.035, 410000),
    ];
    final path = FilmPath([route], [line]);
    expect(path.riderAt(line, .1), isNull);
    expect(path.riderAt(line, .375), isNotNull);
    expect(path.riderAt(line, .625), isNull);
    expect(path.riderAt(line, .8), isNotNull);
    expect(path.riderAt(line, .95), isNull);
  });

  test('a recording entirely inside another outage keeps distance mode', () {
    final interrupted = [
      point(5, 0),
      point(5.01, 10000),
      point(5.03, 400000),
      point(5.04, 410000),
    ];
    final separate = [point(5, 100000), point(5.04, 200000)];
    final path = FilmPath([route], [interrupted, separate]);
    expect(path.riderAt(interrupted, .5), isNull);
    expect(path.riderAt(separate, .5), path.focus(.5));
    expect(path.riderAt(interrupted, .125), isNotNull);
  });

  test('a return leg uses only recordings in its own direction', () {
    final back = [point(5.04, 0), point(5, 4000)];
    final path = FilmPath([route, back], [route, back]);
    expect(path.riderAt(route, .25), isNotNull);
    expect(path.riderAt(back, .25), isNull);
    expect(path.riderAt(route, .75), isNull);
    expect(path.riderAt(back, .75), isNotNull);
  });

  test('the photo pin and the lead coincide on the correct stage', () {
    final other = [point(5, 0, lat: 46), point(5.04, 4000, lat: 46)];
    final path = FilmPath([route, other], []);
    final pin = path.photoPin(world(5.02, 46.001))!;
    expect(pin.progress, closeTo(.75, 1e-8));
    expect((pin.local - path.focus(pin.progress)).distance, lessThan(1e-8));
    final start = path.photoPin(world(5, 46))!;
    expect(path.cursor(start.progress).$1, 1);
    expect(
      (path.cameraFocus(start.progress) - start.local).distance,
      lessThan(.01),
    );
    expect(path.photoPin(world(5.02, 46.004)), isNull);
    expect(FilmPath([], []).photoPin(Offset.zero), isNull);
  });

  test('recording-only photos use the shared clock, excluding GPS holes', () {
    final first = [point(5, 0), point(5.01, 10000), point(5.03, 300000)];
    final second = [point(5.04, 300000), point(5.06, 480000)];
    final path = FilmPath([], [first, second]);
    final pin = path.photoPin(world(5.05, 45.001))!;
    expect(pin.progress, closeTo(390000 / 480000, 1e-8));
    expect(
      (pin.local - path.riderAt(second, pin.progress)!).distance,
      lessThan(1e-8),
    );
    expect(path.photoPin(world(5.02, 45)), isNull);
    final stop = [point(5, 0), point(5, 10000)];
    expect(FilmPath([], [stop]).photoAt(world(5, 45)), 0);
  });
}
