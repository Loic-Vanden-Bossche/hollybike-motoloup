import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_detour.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/positions/background/recording_progress.dart';
import 'package:hollybike/positions/background/ride_points.dart';
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:hollybike/positions/background/service_journal.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'guide_dashboard_test.dart' show point;
import 'guide_detour_test.dart' show choice, plan;
import 'navigation_test.dart' show fix, journey, leave, link, p;

Position _sample(int north, int time) => Position(
  longitude: p(0, north).x,
  latitude: p(0, north).y,
  timestamp: DateTime.fromMillisecondsSinceEpoch(time),
  accuracy: 3,
  altitude: 240,
  altitudeAccuracy: 1,
  heading: 0,
  headingAccuracy: 1,
  speed: 10,
  speedAccuracy: 1,
);

Map _across(Map data) {
  const codec = StandardMessageCodec();
  return codec.decodeMessage(codec.encodeMessage(data)) as Map;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'an opted-in local return survives screen lock, but not a stale service',
    () async {
      for (final close in [false, true]) {
        final source = journey()..automaticLocal = true;
        final data = GuideTransfer().save(source, const GuideOptions(), false)
          ..addAll({'account': 'club', 'localPack': 'ride-32'});
        var now = 0;
        final ready = Completer<void>();
        final service = ServiceGuide(
          'test',
          data,
          (_, _) async {},
          clock: () => now,
          calculateReturn: (account, folder, request, blocked) async {
            expect((account, folder), ('club', 'ride-32'));
            await ready.future;
            return link(request);
          },
        );
        for (final (east, north, time) in [
          (0, 80, 0),
          (90, 90, 2000),
          (120, 100, 4000),
          (140, 110, 6000),
        ]) {
          now = time;
          final sample = _sample(north, time);
          service.accept(
            Position(
              longitude: p(east, north).x,
              latitude: p(east, north).y,
              timestamp: sample.timestamp,
              accuracy: 5,
              altitude: 240,
              altitudeAccuracy: 1,
              heading: 0,
              headingAccuracy: 1,
              speed: 12,
              speedAccuracy: 1,
            ),
          );
        }
        expect(service.session.pending, isNotNull);
        if (close) service.dispose();
        ready.complete();
        await Future<void>.delayed(Duration.zero);
        expect(service.session.connector, close ? isNull : isNotNull);
        if (!close) service.dispose();
      }
    },
  );

  test(
    'un seul plan par révision, même progression et voix après détachement',
    () async {
      final session = journey();
      final sender = GuideTransfer();
      const options = GuideOptions();
      final head = sender.save(session, options, true);
      session.accept(fix(0, 150, 5000), 5000);
      expect(session.announcement(), contains('150 mètres'));
      final change = sender.save(session, options, true);
      expect(change.containsKey('plan'), isFalse);
      final data = _across({...head, ...change});
      expect(
        () => GuideTransfer.restore({...data, 'version': 9}),
        throwsFormatException,
      );
      final audio = <MethodCall>[];
      const channel = MethodChannel('com.hollybike/guidance');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        audio.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final frames = <Map>[];
      var now = 5000;
      final service = ServiceGuide('test', data, (key, frame) async {
        expect(key, 'guideFrame');
        expect(frame['id'], 'test');
        frames.add(frame['frame'] as Map);
      }, clock: () => now);
      addTearDown(service.dispose);
      expect(service.session.at, closeTo(150, 1));
      expect(service.session.next.road, 'D 912');
      expect(frames.single.containsKey('preview'), isFalse);
      expect(frames.single.toString(), isNot(contains('D 912')));
      service.accept(_sample(165, now = 6500));
      expect(audio, isEmpty);
      service.accept(_sample(276, now = 10000));
      await Future<void>.delayed(Duration.zero);
      expect(audio.single.arguments, contains('droite'));
      await service.action('repeat');
      expect(audio, hasLength(2));
      now = 21000;
      service.tick();
      await service.action('repeat');
      expect(audio.last.method, 'stop');
      expect(frames.last['gps'], 'lost');
      await service.action('voice');
      expect(service.voice, isFalse);
      service.accept(_sample(287, now = 22000));
      final restored = GuideTransfer.restore(_across(service.snapshot()));
      expect(restored.fresh(now), isTrue);
      expect(restored.at, closeTo(287, 1));
      expect(restored.moving, isTrue);
      service.dispose();
      final count = frames.length;
      service.accept(_sample(298, now = 23000));
      expect(frames, hasLength(count));
    },
  );

  test(
    'les liaisons et le détour essence survivent au changement de moteur',
    () {
      GuideSession copy(GuideSession session) => GuideTransfer.restore(
        _across(GuideTransfer().save(session, const GuideOptions(), false)),
      );
      final session = journey();
      final request = leave(session);
      expect(session.install(request, link(request), 6000), isTrue);
      final restored = copy(session);
      expect(restored.connector, isNotNull);
      expect(restored.returnAt, session.returnAt);
      expect(restored.remaining, session.remaining);
      final original = plan();
      final rider = GuideSession(original);
      rider.accept(GuideFix(point(300), 0, 3, 0, -1), 0);
      expect(
        rider.addStop(GuideDetour.prepare((original, choice())), 0),
        isTrue,
      );
      final next = copy(rider);
      expect(next.detour!.selection.name, choice().name);
      expect(next.current.length, rider.current.length);
      expect(next.removeStop(), isTrue);
      expect(next.current.length, original.length);
    },
  );

  test(
    'tracé relatif borné, sans liaison à travers une pause ni faux dénivelé',
    () {
      final crossing = ridePoints([
        [179.99, 0],
        [-179.99, 0],
      ]);
      expect(crossing.last.first, closeTo(2224, 1));
      final data = [
        for (var i = 0; i < 16000; i++)
          [i * 5000, 600000 + i * 10, 4500000, 0, 20, 1100],
      ];
      final progress = RecordingProgress();
      final stats = progress.take(data, breaks: {8200})!;
      expect(stats['durationMs'], 15998 * 5000);
      expect(stats.containsKey('altitudeMeters'), isFalse);
      expect(stats.containsKey('ascentMeters'), isFalse);
      final trace = stats['preview'] as List;
      expect(trace.length, lessThanOrEqualTo(128));
      expect(trace.first, [0, 0, null]);
      expect(trace.where((r) => r.isEmpty), hasLength(1));
      data.add([80000000, 760000, 4500000, 500, 20, 1000]);
      expect(progress.take(data)!.containsKey('preview'), isFalse);
    },
  );

  test('le journal privé est le seul fichier écrit et la reprise relit le dernier point', () async {
    final dir = await Directory.systemTemp.createTemp('hollybike-journal');
    addTearDown(() => dir.delete(recursive: true));
    final account = 'a' * 64;
    final root = await Directory('${dir.path}/offline-v1/personal-$account')
        .create(recursive: true);
    final ride = await SoloRide.begin(
      root,
      7,
      null,
      const SoloPlan.free(),
      'Balade',
    );
    final inputs = {
      'id': 'test',
      'version': 1,
      'account': account,
      'personal': true,
      'journal': 'personal-$account/solo-${ride.id}/track.open',
      'owner': 7,
    };
    final service = await ServiceJournal.open(inputs, storage: dir);
    final time = DateTime.now().millisecondsSinceEpoch - 15000;
    final sensors = StreamController<UserAccelerometerEvent>(sync: true);
    service.log.startMotion(sensors.stream);
    sensors.add(
      UserAccelerometerEvent(
        3,
        4,
        0,
        DateTime.fromMillisecondsSinceEpoch(time),
      ),
    );
    expect(await service.append(_sample(0, time)), isTrue);
    expect(service.log.fixes.single[6], 500);
    expect(await service.append(_sample(15, time + 1000)), isFalse);
    expect(await service.append(_sample(55, time + 5000)), isTrue);
    expect(
      service.log.fixes.last,
      hasLength(6),
      reason: 'Mesure trop ancienne',
    );
    await service.log.stopMotion();
    expect(sensors.hasListener, isFalse);
    await sensors.close();
    expect(service.ride!.meters, closeTo(55, 2));
    final copy = await Recording.read(ride.journal!.file, repair: false);
    expect(copy.fixes, service.log.fixes);
    expect(copy.isPersonal, isTrue);
    expect(copy.shared, isFalse);
    for (final invalid in [
      {'owner': 8},
      {'journal': '../track.open'},
      {'version': 2},
    ]) {
      await expectLater(
        ServiceJournal.open({...inputs, ...invalid}, storage: dir),
        throwsFormatException,
      );
    }
  });
}
