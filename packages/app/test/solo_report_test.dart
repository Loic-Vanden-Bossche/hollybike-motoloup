import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_report.dart';
import 'package:hollybike/solo/solo_ride.dart';

final _epoch = DateTime.utc(2026, 12, 27).millisecondsSinceEpoch;

// Legacy six-column journal, with positions given in metres on the equator.
List<int> _fix(
  int second,
  int east, {
  int north = 0,
  int speed = -1,
  int altitude = 100,
  int accuracy = 4,
}) => [
  _epoch + second * 1000,
  (east / 1.11195).round(),
  (north / 1.11195).round(),
  altitude * 10,
  accuracy * 10,
  speed,
];

Future<SoloRide> _ride(
  List<List<int>> fixes, {
  List<int> breaks = const [],
}) async {
  final dir = await Directory.systemTemp.createTemp('hollybike-solo-report-');
  addTearDown(() => dir.delete(recursive: true));
  await File('${dir.path}/ride.json').writeAsString(
    jsonEncode({
      'id': _epoch * 1000,
      'owner': 7,
      'name': 'Ma balade',
      'mode': 'free',
      'meters': 220,
      'seconds': 17,
      'ascent': 12,
      'saved': true,
      'breaks': breaks,
    }),
  );
  final journal = StringBuffer('{"personal":true,"name":"Ma balade"}\n');
  for (final fix in fixes) {
    journal.writeln(jsonEncode(fix));
  }
  await File('${dir.path}/track.open').writeAsString(journal.toString());
  return SoloRide.read(dir);
}

void main() {
  test(
    'Measured acceleration is available only in the private report and curves',
    () async {
      final ride = await _ride([
        [..._fix(0, 0), 0],
        [..._fix(5, 65), 981],
        [..._fix(10, 125), 0],
      ]);
      final report = await SoloReport.load(ride);
      expect(report.journey.avgGForce, closeTo(1 / 3, .001));
      expect(report.journey.maxGForce, closeTo(1, .001));
      final data = jsonDecode(prepareReplay(report.replay(report.path)));
      final labels = (data['metrics'] as List).map((m) => m['label']);
      expect(labels, containsAll(['Accélération', 'Force G', 'Jerk']));
      expect((await ride.trace()).every((p) => p.length == 2), isTrue);
      await ride.approveImport();
      final copy = await SoloRide.restorePrivate(
        ride.dir,
        ride.owner,
        ride.id,
        1,
        jsonDecode(await ride.privatePayload())['ride'],
      );
      expect((await SoloReport.load(copy)).journey, report.journey);
    },
  );

  test('Existing rides have a private report, replay curves and a geometry-only club copy', () async {
    final ride = await _ride([
      _fix(0, 0, speed: 1000),
      _fix(5, 60, speed: 1100, altitude: 112),
      _fix(10, 120, speed: 1200, altitude: 109),
      _fix(17, 220, speed: 1500, altitude: 96),
    ]);
    final report = await SoloReport.load(ride);
    final j = report.journey;
    expect(j.id, -ride.id);
    expect(j.eventId, isNull);
    expect(j.totalDistance, ride.meters);
    expect(j.totalTime, ride.seconds);
    expect(j.totalElevationGain, ride.ascent);
    expect(j.totalElevationLoss, 16);
    expect(j.minElevation, 96);
    expect(j.maxElevation, 112);
    expect(j.avgSpeed, 12);
    expect(j.maxSpeed, 15);
    expect(j.maxGForce, isNull);
    expect(report.summary.mine, isTrue);
    final part = sections(report.path, ride.breaks).single;
    final result = jsonDecode(prepareReplay(report.replay(part)));
    final metrics = result['metrics'] as List;
    expect(metrics.map((m) => m['label']).take(4), [
      'Altitude',
      'Vitesse',
      'Pente',
      'Précision',
    ]);
    expect(metrics[1]['values'].last, closeTo(54, .01));
    expect(result['times'].last, _epoch + 17000);
    final public = await ride.trace();
    expect(report.path, public);
    expect(public.every((p) => p.length == 2), isTrue);
    expect(jsonDecode(prepareReplay(geometry(public)))['metrics'], isEmpty);
  });

  test(
    'Importing and restoring a legacy ride retains its report and replay',
    () async {
      final original = await _ride([
        _fix(0, 0, speed: 500),
        _fix(3, 30, altitude: 110, speed: 800),
        _fix(8, 80, altitude: 98, speed: 1300),
      ]);
      final before = await SoloReport.load(original);
      expect(original.revision, isNull);
      await original.approveImport();
      final body = jsonDecode(await original.privatePayload());
      final phone = await Directory.systemTemp.createTemp('hollybike-restore-');
      addTearDown(() => phone.delete(recursive: true));
      final restored = await SoloRide.restorePrivate(
        phone,
        original.owner,
        original.id,
        1,
        body['ride'],
      );
      final after = await SoloReport.load(restored);
      expect(after.journey, before.journey);
      expect(after.summary.moving, before.summary.moving);
      expect(after.replay(after.path), before.replay(before.path));
    },
  );

  test(
    'Replay sections keep their own measurement ranges after a recorded pause',
    () async {
      final ride = await _ride(
        [
          _fix(0, 0, altitude: 520),
          _fix(4, 70, altitude: 530),
          _fix(300, 1000, altitude: 40, speed: 800),
          _fix(305, 1040, altitude: 50, speed: 1000),
        ],
        breaks: [2],
      );
      final report = await SoloReport.load(ride);
      expect(report.journey.totalElevationLoss, 0);
      expect(report.summary.moving, 9);
      expect(report.summary.unknown, 0);
      final parts = sections(report.path, ride.breaks);
      expect(parts, hasLength(2));
      final first = jsonDecode(prepareReplay(report.replay(parts.first)));
      final last = jsonDecode(prepareReplay(report.replay(parts.last)));
      expect(first['times'], [_epoch, _epoch + 4000]);
      expect(first['metrics'][1]['values'].last, closeTo(63, 1));
      expect(last['times'], [_epoch + 300000, _epoch + 305000]);
      expect(last['metrics'][0]['values'].first, 40);
      expect(last['metrics'][1]['values'].first, closeTo(28.8, .01));
      expect(last['points'].last[2], closeTo(40, 1));
    },
  );

  // Same geometries as backend JourneyDebriefTest, quantized to journal E5 units.
  final straight = [for (var i = 0; i <= 20; i++) _fix(i, i * 10)];
  test(
    'Club and private reports apply the same bend and hairpin thresholds',
    () async {
      final road = [
        ...straight,
        for (var i = 1; i <= 12; i++) _fix(20 + i, 200, north: i * 10),
        for (var i = 1; i <= 14; i++) _fix(32 + i, 200 + i * 10, north: 120),
      ];
      for (final stride in [1, 2]) {
        final ride = await _ride([
          for (var i = 0; i < road.length; i += stride) road[i],
        ]);
        final summary = (await SoloReport.load(ride)).summary;
        expect(summary.left, 1);
        expect(summary.right, 1);
        expect(summary.hairpins, 0);
        expect(summary.sectors, hasLength(12));
        expect(summary.sectors.reduce((a, b) => a + b), 2);
      }
      final turn = await _ride([
        ...straight,
        _fix(21, 200, north: 10),
        _fix(22, 200, north: 20),
        for (var i = 1; i <= 18; i++) _fix(22 + i, 200 - 10 * i, north: 20),
      ]);
      final hairpin = (await SoloReport.load(turn)).summary;
      expect(hairpin.left, 1);
      expect(hairpin.hairpins, 1);
    },
  );

  test(
    'Duplicated positions preserve stop times, minutes and signal gaps',
    () async {
      final ride = await _ride([
        ...straight,
        for (int s = 30; s <= 90; s += 10) _fix(s, 200),
        _fix(91, 210),
        _fix(96, 210),
        _fix(296, 220),
      ]);
      final report = await SoloReport.load(ride);
      expect(report.summary.moving, 21);
      expect(report.summary.stopped, 75);
      expect(report.summary.pauses, 1);
      expect(report.summary.unknown, 200);
      final data = jsonDecode(prepareReplay(report.replay(report.path)));
      expect(data['times'][20], _epoch + 90000);
    },
  );

  test(
    'No invented speed or turns across GPS jumps and inaccurate positions',
    () async {
      final ride = await _ride([
        _fix(0, 0),
        _fix(2, 1000),
        _fix(4, 1010, accuracy: 50),
      ]);
      final report = await SoloReport.load(ride);
      expect(report.journey.maxSpeed, isNull);
      expect(report.journey.avgSpeed, isNull);
      expect(report.summary.turns, isNull);
      expect(report.summary.moving, isNull);
      final data = jsonDecode(prepareReplay(report.replay(report.path)));
      expect(
        (data['metrics'] as List).map((m) => m['label']),
        isNot(contains('Vitesse')),
      );
    },
  );
}
