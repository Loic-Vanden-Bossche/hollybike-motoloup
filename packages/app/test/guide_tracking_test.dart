import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/positions/background/location_background_runner.dart';
import 'package:hollybike/positions/service/my_position_repository.dart';
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';

import 'navigation_test.dart' show journey;

class _Gps extends GeolocatorPlatform {
  final intervals = <Duration>[];
  final streams = <StreamController<Position>>[];
  Completer<void>? cancelling;
  int active = 0, peak = 0;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    intervals.add((locationSettings as AndroidSettings).intervalDuration!);
    final stream = StreamController<Position>(
      sync: true,
      onListen: () {
        active++;
        if (peak < active) peak = active;
      },
      onCancel: () async {
        await cancelling?.future;
        active--;
      },
    );
    streams.add(stream);
    return stream.stream;
  }

  @override
  double distanceBetween(
    double startLatitude,
    double startLongitude,
    double endLatitude,
    double endLongitude,
  ) => 100;

  void emit(int second) {
    streams.last.add(
      Position(
        latitude: 45 + second / 111195,
        longitude: 6,
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          second * 1000,
          isUtc: true,
        ),
        accuracy: 3,
        altitude: 0,
        altitudeAccuracy: 1,
        heading: 120,
        headingAccuracy: 1,
        speed: 10,
        speedAccuracy: 1,
      ),
    );
  }
}

class _Repository extends Fake implements MyPositionServiceRepository {
  final writes = <Position>[];
  @override
  final recordedFixes = <List<int>>[];
  @override
  bool connected = true;
  bool accepted = true;
  Completer<void>? preparing, blocked;
  int starts = 0, stops = 0;
  bool fail = false;

  @override
  bool recording = false;

  @override
  Future<void> init(
    String token,
    String host,
    String eventId, {
    String refreshToken = '',
    String deviceId = '',
  }) async {
    starts++;
    await preparing?.future;
    recordedFixes.clear();
    recording = true;
  }

  @override
  Future<void> callback(Position position) async {
    final generation = starts;
    writes.add(position);
    await blocked?.future;
    if (fail) recording = false;
    if (accepted && recording && generation == starts) {
      recordedFixes.add([
        position.timestamp.millisecondsSinceEpoch,
        (position.longitude * 1e5).round(),
        (position.latitude * 1e5).round(),
        0,
        (position.accuracy * 10).round(),
        (position.speed * 100).round(),
      ]);
    }
  }

  @override
  Future<void> dispose() async {
    recording = false;
    stops++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.hollybike/location_service');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const stop = MethodCall('stop');
  const attach = MethodCall('guidance', true);
  const detach = MethodCall('guidance', false);
  final calls = <MethodCall>[];
  late _Gps gps;
  late _Repository journal;
  late LocationBackgroundRunner runner;
  var elapsed = 0;

  Future<void> start({bool guiding = false}) => runner.handle(
    MethodCall('start', {
      'token': 'test',
      'host': 'example.invalid',
      'eventId': 7,
      if (guiding) 'guiding': true,
    }),
  );
  Future<void> flush() => Future<void>.delayed(Duration.zero);
  Iterable<MethodCall> sent(String method) =>
      calls.where((c) => c.method == method);

  setUp(() {
    final original = GeolocatorPlatform.instance;
    gps = _Gps();
    GeolocatorPlatform.instance = gps;
    journal = _Repository();
    elapsed = 0;
    calls.clear();
    runner = LocationBackgroundRunner(
      repository: journal,
      prepare: () async {},
      elapsed: () => elapsed,
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() async {
      for (final waiter in [
        gps.cancelling,
        journal.preparing,
        journal.blocked,
      ]) {
        if (waiter != null && !waiter.isCompleted) waiter.complete();
      }
      await runner.handle(stop);
      for (final stream in gps.streams) {
        await stream.close();
      }
      GeolocatorPlatform.instance = original;
      messenger.setMockMethodCallHandler(channel, null);
    });
  });

  test('one provider for UI, detached guidance and reattachment while a shared ride ends', () async {
    await runner.handle(const MethodCall('beginGuide', 'A'));
    expect(gps.active, 1);
    gps.emit(0);
    expect(sent('guideFix'), hasLength(1));
    expect(journal.writes, isEmpty);
    await start(guiding: true);
    final data = GuideTransfer().save(journey(), const GuideOptions(), false);
    await runner.handle(MethodCall('detachGuide', {'id': 'A', ...data}));
    expect(sent('guideFrame'), hasLength(1));
    gps.emit(5);
    await flush();
    expect(sent('guideFix'), hasLength(1));
    expect(journal.writes, hasLength(1));
    await runner.handle(const MethodCall('stopShared'));
    expect(gps.active, 1);
    expect(journal.stops, 1);
    expect(
      await runner.dispatch(const MethodCall('takeGuide', 'other')),
      isNull,
    );
    final transfer =
        await runner.dispatch(const MethodCall('takeGuide', 'A')) as Map;
    expect(GuideTransfer.restore(transfer).original.cues.first.road, 'D 912');
    gps.emit(7);
    await flush();
    expect(sent('guideFix'), hasLength(2));
    expect(journal.writes, hasLength(1));
    await runner.handle(const MethodCall('stopGuide', 'A'));
    expect(gps.active, 0);
    expect(gps.peak, 1);
  });

  test('guidance changes one GPS provider without resetting the shared trip or its cadence', () async {
    await start();
    gps.emit(0);
    await flush();
    await runner.handle(attach);
    await runner.handle(attach);
    for (var second = 1; second <= 6; second++) {
      elapsed = second * 1000;
      gps.emit(second);
      await flush();
    }
    await runner.handle(detach);
    gps.emit(7);
    elapsed = 10000;
    gps.emit(10);
    await flush();
    expect(gps.intervals.map((d) => d.inSeconds), [5, 1, 5]);
    expect(gps.peak, 1);
    expect(journal.starts, 1);
    expect(journal.stops, 0);
    expect(journal.writes.map((p) => p.timestamp.second), [0, 5, 10]);
    expect(sent('guideFix'), hasLength(6));
    expect(sent('guideFix').first.arguments, {
      'lat': 45 + 1 / 111195,
      'lng': 6.0,
      'ts': 1000,
      'accuracy': 3.0,
      'speed': 10.0,
      'heading': 120.0,
    });
    expect(sent('position'), hasLength(3));
    expect(sent('position').last.arguments['ts'], '1970-01-01T00:00:10.000Z');
    expect(sent('updateNotification'), hasLength(3));
    expect(sent('updateNotification').last.arguments, {
      'version': 1,
      'durationMs': 10000,
      'averageKmh': 72.0,
      'speed': 36.0,
      'distance': .2,
      'savedAt': 10000,
      'connected': true,
      'approximate': false,
      'canFinish': true,
    });
  });

  test(
    'a rejected fix cannot advance the card or refresh a stale speed',
    () async {
      await start();
      journal.connected = false;
      gps.emit(0);
      await flush();
      final first = sent('updateNotification').single.arguments;
      expect(first['connected'], isFalse);
      expect(first['canFinish'], isFalse);
      elapsed = 5000;
      journal.accepted = false;
      gps.emit(5);
      await flush();
      expect(sent('updateNotification'), hasLength(1));
      elapsed = 10000;
      journal.accepted = journal.connected = true;
      gps.emit(10);
      await flush();
      final latest = sent('updateNotification').last.arguments;
      expect(latest['distance'], .1);
      expect(latest['connected'], isTrue);
      expect(latest['savedAt'], 10000);
    },
  );

  test('burst fixes reach guidance before a blocked journal and never flood the group', () async {
    journal.blocked = Completer<void>();
    await start(guiding: true);
    expect(gps.intervals.single.inSeconds, 1);
    gps.emit(0);
    gps.streams.last.addError(StateError('Provider temporarily unavailable'));
    gps.emit(5);
    gps.emit(10);
    elapsed = 6000;
    gps.emit(11);
    await flush();
    expect(sent('guideFix'), hasLength(4));
    expect(sent('position'), isEmpty);
    expect(journal.writes, hasLength(1));
    journal.blocked!.complete();
    await flush();
    gps.emit(12);
    await flush();
    gps.emit(20);
    await flush();
    expect(sent('guideFix'), hasLength(6));
    expect(sent('position'), hasLength(2));
    expect(journal.writes.map((p) => p.timestamp.second), [0, 12]);
  });

  test(
    'stop supersedes an unfinished start and a pending cadence switch',
    () async {
      journal.preparing = Completer<void>();
      final initial = start(guiding: true);
      await flush();
      final cancel = runner.handle(stop);
      journal.preparing!.complete();
      await Future.wait([initial, cancel]);
      expect(journal.stops, 1);
      expect(gps.streams, isEmpty);
      await start();
      gps.cancelling = Completer<void>();
      final change = runner.handle(attach);
      await flush();
      final end = runner.handle(stop);
      gps.cancelling!.complete();
      await Future.wait([change, end]);
      expect(gps.streams, hasLength(1));
      expect(gps.active, 0);
      expect(journal.stops, 2);
      await runner.handle(attach);
      expect(gps.streams, hasLength(1));
    },
  );

  test(
    'a journal failure stops tracking exactly once, even with live guidance',
    () async {
      await start(guiding: true);
      journal.fail = true;
      gps.emit(0);
      await flush();
      expect(sent('guideFix'), hasLength(1));
      expect(sent('recordingFailed'), hasLength(1));
      expect(sent('position'), isEmpty);
      expect(gps.active, 0);
      await runner.handle(stop);
      expect(journal.stops, 1);
    },
  );

  test(
    'a late shared fix cannot restart sharing under an active guide',
    () async {
      await runner.handle(const MethodCall('beginGuide', 'A'));
      await start(guiding: true);
      journal.blocked = Completer<void>();
      gps.emit(0);
      await runner.handle(const MethodCall('stopShared'));
      journal.blocked!.complete();
      await flush();
      elapsed += 6000;
      gps.emit(6);
      await flush();
      expect(sent('recordingFailed'), isEmpty);
      expect(sent('position'), isEmpty);
      expect(sent('guideFix'), hasLength(2));
      expect(journal.writes, hasLength(1));
      expect(gps.active, 1);
    },
  );

  test('a provider closing repeatedly without a fix does not spin', () async {
    await runner.handle(const MethodCall('beginGuide', 'A'));
    await gps.streams.last.close();
    await flush();
    expect(gps.streams, hasLength(2));
    await gps.streams.last.close();
    await flush();
    expect(gps.streams, hasLength(2));
    expect(sent('guideFinished').single.arguments['id'], 'A');
  });

  test('late journal completions cannot update a replacement trip', () async {
    journal.blocked = Completer<void>();
    await start();
    gps.emit(0);
    await runner.handle(stop);
    await start(guiding: true);
    journal.blocked!.complete();
    await flush();
    expect(sent('position'), isEmpty);
    gps.emit(2);
    await flush();
    expect(sent('position'), hasLength(1));
    expect(sent('updateNotification').single.arguments['distance'], 0);
  });
}
