import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/profile/rider/logbook.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/profile/rider/rider_service.dart';
import 'package:hollybike/profile/widgets/journey_outlines.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

class _Source extends Fake implements RiderSource {
  final calls = <List<int>>[];
  final requests = <Completer<List<RiderJson>>>[];
  bool closed = false;

  @override
  Future<List<RiderJson>> outlines(List<int> ids) {
    calls.add(ids);
    final request = Completer<List<RiderJson>>();
    requests.add(request);
    return request.future;
  }

  @override
  void close() => closed = true;
}

UserJourney _ride(int id) => UserJourney.fromJson({
  'id': id,
  'file': 'trace',
  'created_at': '2026-12-18T18:39:00Z',
});

RiderJson _row(int id) => {
  'id': id,
  'lines': [
    [
      [5, 45],
      [5, 46],
    ],
  ],
};

void main() {
  test(
    'projected legs keep aspect, breaks, direction and immutable points',
    () {
      final route = JourneyOutline.parse([
        [
          [179, 59],
          [-179, 59],
          [double.nan, 0],
          [-179, 60],
          [-179, 61],
        ],
        [
          [0, 0],
          [200, 190],
          [1, 1],
        ],
      ])!;
      expect(route.lines, hasLength(2));
      final frame = PreviewFrame(route.lines, const Size(300, 240));
      final start = frame.trace.first.first, end = frame.trace.last.last;
      // 2 degrees across the date line at 60° span about one degree latitude.
      expect((end.dx - start.dx) / (start.dy - end.dy), closeTo(.5, .001));
      expect(end.dx, greaterThan(start.dx));
      expect(route.lines.first.first, [179, 59]);
      expect(() => route.lines.first.first[0] = 0, throwsUnsupportedError);
      expect(() => route.lines.clear(), throwsUnsupportedError);
      expect(() => route.lines.first.add([0, 0]), throwsUnsupportedError);
      expect(JourneyOutline.parse(null), isNull);
      expect(
        JourneyOutline.parse([
          [
            [1, 2],
            [1, 2],
          ],
        ]),
        isNull,
      );
    },
  );

  test('only fetch missing positive IDs in batches of at most 16', () async {
    final source = _Source();
    final outlines = JourneyOutlines(source);
    addTearDown(outlines.dispose);
    final page = [for (var i = 1; i <= 16; i++) _ride(i)];
    outlines.update([...page, _ride(1), _ride(-1), _ride(0), _ride(17)]);
    outlines.update([...page, _ride(17), _ride(18)]);
    expect(source.calls, [
      [for (var i = 1; i <= 16; i++) i],
      [17],
      [18],
    ]);
    source.requests[0].complete([_row(1), _row(42)]);
    source.requests[1].complete([]);
    source.requests[2].completeError(StateError('offline'));
    await Future<void>.delayed(Duration.zero);
    expect(outlines[1]!.lines.single.first, [5, 45]);
    expect(outlines[42], isNull);
    outlines.update([...page, _ride(17), _ride(18)]);
    expect(source.calls, hasLength(4));
    expect(source.calls.last, [18]);
    source.requests.last.complete([_row(18)]);
    await Future<void>.delayed(Duration.zero);
    expect(outlines[18], isNotNull);
    outlines.update([]);
    expect(outlines[18], isNull);
  });

  test(
    'a previous search or disposed profile cannot publish late paths',
    () async {
      final source = _Source();
      final outlines = JourneyOutlines(source);
      var changes = 0;
      outlines.update([_ride(1)]);
      outlines.watch(1).addListener(() => changes++);
      outlines.update([_ride(2)]);
      outlines.update([_ride(1)]);
      outlines.watch(1).addListener(() => changes++);
      source.requests.first.complete([_row(1)]);
      await Future<void>.delayed(Duration.zero);
      expect(outlines[1], isNull);
      expect(changes, 0);
      source.requests.last.complete([_row(1)]);
      await Future<void>.delayed(Duration.zero);
      expect(changes, 1);
      outlines.dispose();
      source.requests[1].complete([_row(2)]);
      await Future<void>.delayed(Duration.zero);
      expect(source.closed, isTrue);
      expect(changes, 1);
      expect(outlines[1], isNull);
      expect(outlines[2], isNull);
    },
  );

  test('large responses only update listeners for their own rows', () async {
    final source = _Source();
    final outlines = JourneyOutlines(source);
    addTearDown(outlines.dispose);
    outlines.update([_ride(1)]);
    var first = 0;
    outlines.watch(1).addListener(() => first++);
    source.requests.single.complete([_row(1)]);
    await Future<void>.delayed(Duration.zero);
    expect(first, 1);
    outlines.update([_ride(1), _ride(2)]);
    final ready = Completer<void>();
    outlines.watch(2).addListener(() => ready.complete());
    source.requests.last.complete([
      {
        'id': 2,
        'lines': [
          List.generate(1200, (i) => [5.0, 45 + i / 10000]),
        ],
      },
    ]);
    await ready.future;
    expect(outlines[2]?.lines.single.length, 1200);
    expect(first, 1);
  });
}
