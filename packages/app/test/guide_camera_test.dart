import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_map.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation_test.dart' show fix, journey, leave, link, p;

Map<String, Object?> frame(GuideSession session, {bool valid = true}) =>
    GuideMapFrames().next(
      GuideMap(
        session: session,
        day: true,
        valid: valid,
        pins: const [],
        insets: EdgeInsets.zero,
        fallback: const SizedBox(),
      ),
      reduced: false,
    );

void main() {
  test(
    'Guidance sends only resolved club colors once, not on each GPS fix',
    () {
      final session = journey();
      final colors = HollyTheme.club(Brightness.light, {
        'accent': '#42146c',
        'action': '#96215a',
        'label': 'Private name',
      }).colorScheme;
      final view = GuideMap(
        session: session,
        day: true,
        clubColors: colors,
        valid: true,
        pins: const [],
        insets: EdgeInsets.zero,
        fallback: const SizedBox(),
      );
      final frames = GuideMapFrames();
      final first = frames.script(view, reduced: false)!;
      // The display accent has been adjusted for contrast with the caption.
      final accent = colors.secondary.toARGB32().toRadixString(16).substring(2);
      expect(accent, isNot('42146c'));
      expect(first, contains('"accent":"#$accent"'));
      expect(first, contains('"action":"#96215a"'));
      expect(first, isNot(contains('Private name')));
      expect(frames.script(view, reduced: false), isNull);
      session.accept(fix(6, 90, 0), 0);
      expect(frames.script(view, reduced: false)!, isNot(contains('"club"')));
      expect(frame(session), isNot(contains('club')));
    },
  );

  test(
    'the camera follows the matched street without changing the GPS fix',
    () {
      final session = journey();
      final sample = fix(6, 90, 0, heading: 8);
      expect(session.accept(sample, 0), isTrue);
      final data = frame(session);
      expect(data['aligned'], isTrue);
      expect(data['center'], session.current.point(session.at).coordinates);
      expect(data['heading'], closeTo(0, .01));
      expect(data['approach'], isNull);
      expect(session.fix, same(sample));
      expect(session.fix!.point.coordinates, p(6, 90).coordinates);
      expect(session.heading, 8);
      expect(session.gap, closeTo(6, .1));
      expect(session.until, closeTo(210, .2));

      // Cross-track noise while stopped must neither rotate the map nor
      // restart the WebView animation or upload the GPX again.
      final cache = GuideMapFrames();
      final view = GuideMap(
        session: session,
        day: true,
        valid: true,
        pins: const [],
        insets: EdgeInsets.zero,
        fallback: const SizedBox(),
      );
      expect(cache.script(view, reduced: false), isNotNull);
      session.accept(fix(3, 90, 1000, speed: 0, heading: 173), 1000);
      expect(cache.script(view, reduced: false), isNull);
      expect(session.fix!.point.coordinates, p(3, 90).coordinates);
    },
  );

  test('a distant, inaccurate, sideways or ambiguous fix stays unsnapped', () {
    for (final sample in [
      fix(23, 100, 0),
      fix(6, 100, 0, accuracy: 36),
      fix(6, 100, 0, accuracy: 0),
      fix(6, 100, 0, heading: 90),
      fix(6, 100, 0, heading: -1),
      fix(55, 100, 0),
    ]) {
      final session = journey()..accept(sample, 0);
      final data = frame(session);
      expect(data['aligned'], isFalse);
      expect(data['center'], sample.point.coordinates);
    }
    final parallel = GuideRoute.read({
      'points': [
        [...p(0, 0).coordinates, 0],
        [...p(0, 200).coordinates, 200],
        [...p(12, 200).coordinates, 212],
        [...p(12, 0).coordinates, 412],
      ],
    });
    final between = GuideSession(parallel)..accept(fix(6, 100, 0, speed: 0), 0);
    expect(frame(between)['aligned'], isFalse);
    expect(frame(between)['center'], p(6, 100).coordinates);
    final moving = GuideSession(parallel)
      ..accept(fix(6, 100, 0, heading: 180), 0);
    expect(frame(moving)['aligned'], isTrue);
    expect(moving.at, closeTo(312, .1));
  });

  test('passing the departure on another street cannot start turn advice', () {
    final session = journey();
    // Location acquisition can finish after the rider has started moving.
    session.accept(fix(23, 12, 0, speed: 8), 0);
    expect(session.approachingStart, isTrue);
    expect(frame(session)['turn'], isNull);
    expect(session.announcement(repeatTurn: true), isNull);
    for (final t in [3000, 5000, 7000]) {
      session.accept(fix(23, t / 100, t), t);
      expect(session.off, isTrue);
      expect(session.at, 0);
      expect(frame(session)['turn'], isNull);
      expect(
        session.announcement(repeatTurn: true),
        isNot(contains('Tournez')),
      );
    }
    expect(session.deviated, isTrue);
    expect(session.request(7000)!.start, same(session.fix!.point));
  });

  test('a nearby departure has a separate GPS point until the rider joins', () {
    final session = journey();
    for (final sample in [
      fix(23, -2, 0, speed: 0),
      fix(18, 3, 1000, speed: 4, heading: 285),
      fix(12, 8, 2000, speed: 5, heading: 290),
    ]) {
      session.accept(sample, sample.time);
      final data = frame(session);
      expect(data['approach'], sample.point.coordinates);
      expect(data['center'], session.original.path.first.coordinates);
      expect(data['aligned'], isFalse);
      expect(data.containsKey('turn'), isFalse);
      expect(session.announcement(repeatTurn: true), isNull);
    }
    expect(frame(session, valid: false).containsKey('approach'), isFalse);
    session.accept(fix(4, 17, 3000), 3000);
    expect(frame(session)['aligned'], isTrue);
    expect(frame(session)['approach'], isNull);
    expect(frame(session)['direction'], 'right');
    expect(session.moving, isTrue);
  });

  test(
    'behind the start, wrong way and lost GPS never project a rider forward',
    () {
      final session = journey()..accept(fix(0, -7, 0, speed: 0), 0);
      expect(frame(session)['aligned'], isFalse);
      session.accept(fix(4, 80, 2000), 2000);
      expect(frame(session)['aligned'], isTrue);
      expect(frame(session, valid: false)['aligned'], isFalse);
      session.suspend();
      expect(frame(session)['valid'], isFalse);
      expect(frame(session)['aligned'], isFalse);
      for (final t in [4000, 5000, 6000]) {
        session.accept(fix(4, 120 - t / 100, t, heading: 180), t);
        expect(frame(session)['aligned'], isFalse);
      }
      expect(session.wrongWay, isTrue);
      expect(frame(session)['center'], session.fix!.point.coordinates);
      expect(frame(session)['turn'], isNull);
    },
  );

  test(
    'alignment switches to the active return leg and back to the original',
    () {
      final session = journey();
      final request = leave(session);
      final raw = session.fix!;
      expect(request.start, same(raw.point));
      expect(frame(session)['aligned'], isFalse);
      final connector = link(request);
      expect(session.install(request, connector, 6100), isTrue);
      final joined = frame(session);
      expect(session.fix, same(raw));
      expect(joined['aligned'], isTrue);
      expect(joined['center'], connector.path.first.coordinates);
      expect(session.gap, closeTo(0, .01));
      session.accept(GuideFix(request.end, 19000, 4, 8, 90), 19000);
      final original = frame(session);
      expect(original['link'], isFalse);
      expect(
        original['center'],
        session.original.point(session.at).coordinates,
      );
    },
  );
}
