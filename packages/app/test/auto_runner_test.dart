import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/positions/background/location_background_runner.dart';
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:hollybike/positions/service/my_position_repository.dart';

import 'navigation_test.dart' show journey, p;

class _Gps extends GeolocatorPlatform {
  final fixes = StreamController<Position>.broadcast(sync: true);
  final intervals = <Duration>[];

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    intervals.add((locationSettings as AndroidSettings).intervalDuration!);
    return fixes.stream;
  }

  void emit() {
    final point = p(0, 60);
    fixes.add(
      Position(
        latitude: point.y,
        longitude: point.x,
        timestamp: DateTime.now(),
        accuracy: 3,
        altitude: 0,
        altitudeAccuracy: 1,
        heading: 0,
        headingAccuracy: 1,
        speed: 12,
        speedAccuracy: 1,
      ),
    );
  }
}

class _Journal extends Fake implements MyPositionServiceRepository {
  @override
  bool recording = false;

  @override
  Future<void> init(
    String token,
    String host,
    String eventId, {
    String refreshToken = '',
    String deviceId = '',
  }) async => recording = true;

  @override
  Future<void> dispose() async => recording = false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.hollybike/location_service');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final messages = <MethodCall>[];
  late _Gps gps;
  late _Journal journal;
  late LocationBackgroundRunner runner;

  MethodCall start(String method, {String id = 'a'}) => MethodCall(method, {
    'id': id,
    ...GuideTransfer().save(journey(), const GuideOptions(), false),
  });
  const project = MethodCall('guideAction', {'id': 'a', 'command': 'autoOn'});
  const stop = MethodCall('stopGuide', 'a');
  Map getFrame() => messages.last.arguments['frame'] as Map;

  setUp(() {
    final previous = GeolocatorPlatform.instance;
    gps = _Gps();
    GeolocatorPlatform.instance = gps;
    journal = _Journal();
    runner = LocationBackgroundRunner(
      repository: journal,
      prepare: () async {},
    );
    messages.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      messages.add(call);
      return null;
    });
    addTearDown(() async {
      await runner.handle(const MethodCall('stop'));
      GeolocatorPlatform.instance = previous;
      await gps.fixes.close();
      messenger.setMockMethodCallHandler(channel, null);
    });
  });

  test('a projected guide matches GPS without a phone screen and only its owner can stop it', () async {
    await runner.handle(start('startAutoGuide'));
    expect(gps.intervals.single.inSeconds, 1);
    expect(getFrame(), isNot(contains('auto')));
    await runner.handle(project);
    expect(getFrame()['auto']['route'], isNotEmpty);
    await expectLater(
      runner.handle(start('startAutoGuide', id: 'b')),
      throwsStateError,
    );
    await runner.handle(const MethodCall('stopGuide', 'b'));
    gps.emit();
    expect(getFrame()['auto']['turnMeters'], closeTo(240, .1));
    expect(getFrame()['auto']['online'], isFalse);
    expect(
      messages.every(
        (m) => m.method == 'guideFrame' && m.arguments['id'] == 'a',
      ),
      isTrue,
    );
    expect(journal.recording, isFalse);
    await runner.handle(stop);
    expect(gps.fixes.hasListener, isFalse);
  });

  test('a club recording rejects simulation and returns to its cadence after real guidance', () async {
    await runner.handle(
      const MethodCall('start', {
        'token': 'test',
        'host': 'example.invalid',
        'eventId': 7,
      }),
    );
    await expectLater(runner.handle(start('simulateGuide')), throwsStateError);
    expect(messages, isEmpty);
    await runner.handle(start('startAutoGuide'));
    await runner.handle(stop);
    expect(journal.recording, isTrue);
    expect(gps.fixes.hasListener, isTrue);
    expect(gps.intervals.map((d) => d.inSeconds), [5, 1, 5]);
  });

  testWidgets(
    'AUTO_DRIVE projects test positions without opening GPS or a journal, then stops',
    (tester) async {
      // Queue, periodic timers and cleanup must all use the widget's clock.
      final simulation = LocationBackgroundRunner(
        repository: journal,
        prepare: () async {},
      );
      await simulation.handle(start('simulateGuide'));
      try {
        await simulation.handle(project);
        expect(getFrame()['auto'], isNot(contains('position')));
        await tester.pump(const Duration(seconds: 1));
        expect(getFrame()['auto']['position'], isNotEmpty);
        expect(getFrame()['auto']['speed'], 14);
        expect(gps.intervals, isEmpty);
        expect(journal.recording, isFalse);
        expect(messages.map((m) => m.method), everyElement('guideFrame'));
      } finally {
        await simulation.handle(stop);
      }
      final count = messages.length;
      await tester.pump(const Duration(seconds: 40));
      expect(messages, hasLength(count));
      expect(gps.intervals, isEmpty);
    },
  );
}
