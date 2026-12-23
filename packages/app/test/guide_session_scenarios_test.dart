import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';

import 'navigation_test.dart' show fix, journey, leave, link, p;

GuideSession _line(List<(int, int)> points, {List<Map>? stops}) {
  final rows = <List<double>>[];
  var length = 0.0;
  Location? previous;
  for (final (east, north) in points) {
    final here = p(east, north);
    if (previous != null) length += previous.distance(here);
    rows.add([...here.coordinates, length]);
    previous = here;
  }
  return GuideSession(GuideRoute.read({'points': rows, 'schedule': ?stops}));
}

void main() {
  test(
    'a 1 Hz GPS confirms one departure and one return, even after jitter',
    () {
      final s = journey();
      final spoken = <String>[];
      for (final (second, east) in [
        0,
        42,
        48,
        65,
        72,
        81,
        95,
        83,
        34,
        39,
        20,
        6,
      ].indexed) {
        final time = second * 1000;
        expect(s.accept(fix(east, 70, time), time), isTrue);
        final message = s.announcement();
        if (message != null) spoken.add(message);
        if (second < 5) expect(s.deviated, isFalse);
        if (second >= 5 && second < 10) expect(s.deviated, isTrue);
      }
      expect(spoken, ['Vous avez quitté le tracé', 'Retour sur le tracé']);
      expect(s.off, isFalse);
    },
  );

  test('a single bad fix does not confirm a departure across signal loss', () {
    final s = journey();
    s.accept(fix(0, 80, 0), 0);
    s.accept(fix(45, 80, 1000), 1000);
    s.accept(fix(65, 80, 2000), 2000);
    s.accept(fix(65, 80, 13500), 13500);
    expect(s.deviated, isFalse);
    expect(s.request(13500), isNull);
    expect(s.announcement(), isNull);
  });

  test('opposite movement is detected when speed and bearing are missing', () {
    final s = journey();
    for (var i = 0; i < 4; i++) {
      final time = i * 1000;
      s.accept(fix(0, 160 - 16 * i, time, speed: -1, heading: -1), time);
    }
    expect(s.moving, isTrue);
    expect(s.wrongWay, isTrue);
    expect(s.announcement(), contains('opposé'));
    expect(s.announcement(), isNull);
    s.accept(fix(0, 112, 4000, speed: 0), 4000);
    expect(s.wrongWay, isTrue);
    s.accept(fix(0, 131, 5000), 5000);
    expect(s.wrongWay, isFalse);
    expect(s.off, isFalse);
  });

  test(
    'an out-and-back ride announces the U-turn twice and finishes only once',
    () {
      final s = _line([(0, 0), (0, 500), (0, 0)]);
      final speech = <String>[];
      for (var i = 0; i <= 100; i++) {
        final time = i * 1000;
        final north = i <= 50 ? i * 10 : 1000 - i * 10;
        expect(
          s.accept(fix(0, north, time, heading: i > 50 ? 180 : 0), time),
          isTrue,
        );
        expect(s.off || s.wrongWay, isFalse);
        if (i < 98) {
          expect(s.at, closeTo(i * 10, .1));
          expect(s.arrived, isFalse);
        }
        final message = s.announcement();
        if (message != null) speech.add(message);
      }
      expect(s.arrived, isTrue);
      expect(speech.where((s) => s.contains('Demi-tour')), hasLength(2));
      expect(speech.where((s) => s == 'Vous êtes arrivé'), hasLength(1));
    },
  );

  test(
    'rejects duplicate timestamps but recovers from a device clock correction',
    () {
      final s = journey();
      expect(s.accept(fix(0, 80, 60000), 60000), isTrue);
      expect(s.accept(fix(0, 95, 60000), 60000), isFalse);
      expect(s.accept(fix(0, 95, 5000), 5000), isTrue);
      expect(s.at, closeTo(95, 1));
      expect(s.fresh(5000), isTrue);
    },
  );

  test('starting by the final street of a loop cannot end the trip', () {
    final s = _line([(0, 0), (0, 300), (300, 300), (300, 0), (0, 0)]);
    s.accept(fix(9, 0, 0, speed: 0), 0);
    expect(s.arrived, isFalse);
    expect(s.at, lessThan(20));
    s.accept(fix(6, 0, 30000, speed: 0), 30000);
    expect(s.arrived, isFalse);
    s.accept(fix(0, 25, 32000), 32000);
    expect(s.at, closeTo(25, .1));
    s.accept(fix(120, 0, 110000, heading: 270), 110000);
    s.accept(fix(10, 0, 117000, heading: 270), 117000);
    expect(s.arrived, isTrue);
  });

  test(
    'short trips respect the last turn and actual destination before arrival',
    () {
      final short = _line([(0, 0), (0, 18)]);
      short.accept(fix(0, 0, 0, speed: 0), 0);
      expect(short.arrived, isFalse);
      short.accept(fix(0, 17, 2000), 2000);
      expect(short.arrived, isTrue);

      final s = _line([(0, 0), (0, 300), (20, 300)]);
      s.accept(fix(0, 299, 0), 0);
      expect(s.arrived, isFalse);
      expect(s.next.direction, Direction.right);
      s.accept(fix(19, 300, 2000, heading: 90), 2000);
      expect(s.arrived, isTrue);
    },
  );

  test('passing the finish on a parallel road is not arrival', () {
    final s = journey();
    s.accept(fix(892, 745, 0, accuracy: 36, heading: 90), 0);
    expect(s.arrived, isFalse);
    expect(s.announcement(), isNot('Vous êtes arrivé'));
  });

  test('the trip stays finished after passing the destination', () {
    final s = journey();
    s.accept(fix(865, 700, 0, heading: 90), 0);
    s.accept(fix(899, 700, 2000, heading: 90), 2000);
    expect(s.announcement(), 'Vous êtes arrivé');
    for (var t = 5000; t <= 12000; t += 1000) {
      s.accept(fix(900 + t / 80, 700, t, heading: 90), t);
      expect(s.arrived, isTrue);
      expect(s.announcement(), isNull);
      expect(s.request(t), isNull);
    }
  });

  test('a return leg never jumps over a planned fuel stop without a pause', () {
    final s = _line(
      [(0, 0), (0, 2000)],
      stops: [
        {'meters': 220, 'kind': 'fuel', 'name': 'Relais'},
      ],
    );
    final req = leave(s);
    expect(req.target, 220);
    expect(req.end.distance(p(0, 220)), lessThan(1));
  });

  test('a late link cannot overwrite a return near an imminent turn', () {
    final s = journey();
    final req = leave(s);
    s.accept(fix(0, 284, 10000), 10000);
    expect(s.install(req, link(req), 10000), isFalse);
    expect(s.announcement(), contains('Tournez à droite'));
    expect(s.announcement(), isNull);
  });

  test(
    'an interrupted return leg recovers on the connector after a tunnel',
    () {
      final s = journey();
      final req = leave(s);
      final trail = _line([
        (140, 110),
        (140, -1200),
        (30, -1200),
        (30, 300),
        (80, 300),
      ]);
      final route = GuideRoute.read({
        'points': [
          for (final (i, point) in trail.original.path.indexed)
            [...point.coordinates, trail.original.distances[i]],
        ],
      }, connector: true);
      expect(s.install(req, route, 6100), isTrue);
      s.accept(fix(30, 110, 150000, heading: 0), 150000);
      expect(s.connector, same(route));
      expect(s.at, closeTo(2730, 1));
      expect(s.off, isFalse);
    },
  );
}
