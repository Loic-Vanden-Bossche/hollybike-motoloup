import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/drive_radar.dart';

void main() {
  testWidgets('Only opted-in, visible dashboards fetch and refresh the radar', (
    t,
  ) async {
    final writes = <Map<String, Object>?>[];
    var requests = 0;
    final feed = DriveRadar(
      writes.add,
      load: () async {
        requests++;
        if (requests == 2) throw const FormatException('Network error');
        if (requests == 3) return null;
        return (time: 123, path: '/v2/radar/4bad0');
      },
    );
    feed.active = false;
    await t.pump(const Duration(minutes: 5));
    expect(writes, isEmpty);
    expect(requests, 0);
    feed.active = true;
    await t.pump();
    expect(writes, [
      {'loading': true},
      {'time': 123, 'path': '/v2/radar/4bad0'},
    ]);
    feed.active = true;
    await t.pump(const Duration(minutes: 4, seconds: 59));
    expect(requests, 1);
    await t.pump(const Duration(seconds: 1));
    expect(writes.last, {'failed': true});
    await t.pump(const Duration(minutes: 5));
    expect(requests, 3);
    expect(writes.last, {'failed': true});
    feed.active = false;
    await t.pump(const Duration(hours: 8));
    expect(requests, 3);
    expect(writes.last, isNull);
    feed.active = true;
    await t.pump();
    expect(writes.last?['time'], 123);
    feed.dispose();
    await t.pump(const Duration(hours: 1));
    expect(requests, 4);
  });

  testWidgets(
    'A previous dashboard cannot paint over a resumed or closed one',
    (t) async {
      final writes = <Map<String, Object>?>[];
      final loads = <Completer<RadarObservation?>>[];
      final feed = DriveRadar(
        writes.add,
        load: () {
          final result = Completer<RadarObservation?>();
          loads.add(result);
          return result.future;
        },
      );
      feed.active = true;
      feed.active = false;
      feed.active = true;
      loads.last.complete((time: 2, path: '/v2/radar/cd'));
      await t.pump();
      loads.first.complete((time: 1, path: '/v2/radar/ab'));
      await t.pump();
      expect(writes.last?['time'], 2);
      await t.pump(const Duration(minutes: 5));
      expect(loads, hasLength(3));
      feed.dispose();
      loads.last.completeError(StateError('Closed'));
      await t.pump();
      expect(writes.last?['time'], 2);
    },
  );
}
