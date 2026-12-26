import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/film/film_path.dart';

Sample point(num lon, num at, {num lat = 45}) =>
    (xy: world(lon, lat), at: at.toDouble());

void main() {
  final route = [point(5, 0), point(5.04, 4000)];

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
