import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/positions/background/recording_progress.dart';
import 'package:hollybike/positions/background/ride_service.dart';
import 'package:hollybike/positions/background/tracking_nav_intent.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart' show ListenableProvider;

List<int> _point(int at, int east, {int speed = 1000, int accuracy = 30}) => [
  at,
  600000 + east,
  4500000,
  0,
  accuracy,
  speed,
];

class _Auth extends Fake implements AuthBloc {
  @override
  AuthState state = AuthConnected(
    authSession: AuthSession(
      token: '',
      refreshToken: '',
      deviceId: 'local',
      host: 'example.invalid',
      email: 'rider@example.invalid',
    ),
  );
}

class _Library extends Fake with ChangeNotifier implements OfflineLibrary {
  _Library(this.session, this.active);
  @override
  final SessionKey session;
  @override
  Recording? active;
  @override
  bool get closed => false;
  @override
  bool get starting => false;
  int commits = 0;
  Recording? committed;
  @override
  Future<void> finish(Recording log) async {
    committed = log;
    commits++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the card resumes from durable points, ignoring bad jumps and gaps', () {
    final stats = RecordingProgress();
    final points = [_point(0, 0), _point(5000, 100)];
    final first = stats.take(points)!;
    final km = first['distance'] as double;
    expect(km, closeTo(.079, .002));
    expect(first['speed'], 36);
    expect(stats.take(points), isNull);
    points.addAll([
      _point(10000, 20000),
      _point(15000, 20010, speed: 0),
      _point(500000, 20050),
      _point(505000, 20100, accuracy: 850),
    ]);
    final poor = stats.take(points)!;
    expect(poor['distance'], km);
    expect(poor['approximate'], isTrue);
    expect(poor, isNot(contains('speed')));
    expect(poor['durationMs'], 20000);
  });

  test('private metrics use the solo log and never invent a speed', () {
    final data = RecordingProgress().take([
      _point(5000, 12, speed: -1),
    ], personalMeters: 42710);
    expect(data, {
      'version': 1,
      'durationMs': 0,
      'distance': 42.71,
      'savedAt': 5000,
      'approximate': false,
      'canFinish': false,
    });
  });

  const ride = MethodChannel('com.hollybike/guide_service');
  const nav = MethodChannel('com.hollybike/nav_intent');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  test('une confirmation de fin est liée au même suivi partagé à chaque vérification', () async {
    TrackingNavIntent.initialize();
    var current = 'initial';
    messenger.setMockMethodCallHandler(nav, (call) async {
      if (call.method == 'getPendingNavIntent') {
        return {'eventId': 7, 'owner': current};
      }
      expect(call.method, 'canFinishShared');
      return call.arguments['owner'] == current &&
          call.arguments['eventId'] == 7;
    });
    addTearDown(() {
      nav.setMethodCallHandler(null);
      messenger.setMockMethodCallHandler(nav, null);
    });
    final event = TrackingNavIntent.stream.first;
    await TrackingNavIntent.checkPendingNavIntent();
    expect(await event, 7);
    expect(TrackingNavIntent.consumePendingTerminate(8), isNull);
    final owner = TrackingNavIntent.consumePendingTerminate(7)!;
    expect(TrackingNavIntent.consumePendingTerminate(7), isNull);
    expect(await TrackingNavIntent.canFinish(7, owner), isTrue);
    current = 'replacement';
    expect(await TrackingNavIntent.canFinish(7, owner), isFalse);
  });

  test('local taps and controls never become club event IDs', () async {
    TrackingNavIntent.initialize();
    addTearDown(() => nav.setMethodCallHandler(null));
    final events = <int>[];
    final listener = TrackingNavIntent.stream.listen(events.add);
    addTearDown(listener.cancel);
    final tap = TrackingNavIntent.local.first;
    await messenger.handlePlatformMessage(
      nav.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('openLocalRecording', {'id': 'solo', 'change': true}),
      ),
      (_) {},
    );
    expect(await tap, (id: 'solo', change: true));
    expect(events, isEmpty);
  });

  testWidgets(
    'a local stop requires confirmation on the same stationary ride',
    (t) async {
      final auth = _Auth();
      final now = DateTime.now().millisecondsSinceEpoch;
      final log = Recording(
        File('unused'),
        {'event': 8},
        [_point(now - 5000, 0), _point(now, 10, speed: 0)],
      );
      final library = _Library(auth.state.authSession!.key, log);
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(ride, (call) async {
        calls.add(call);
        return call.method == 'localStart' ? 'active' : true;
      });
      final id = await RideService.bindRecording(
        {'personal': false},
        sample: (_) {},
        written: (_) {},
        failed: () => fail('failed'),
      );
      expect(calls.single.arguments['id'], id);
      await t.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<AuthBloc>.value(value: auth),
            ListenableProvider<OfflineLibrary?>.value(value: library),
          ],
          child: const MaterialApp(home: Scaffold(body: Text('Balade'))),
        ),
      );
      final context = t.element(find.text('Balade'));
      Future<void> prompt(String owner) async {
        unawaited(
          openRecordingNotification(context, (id: owner, change: true)),
        );
        await t.pumpAndSettle();
      }

      await prompt('superseded');
      expect(find.text('Terminer'), findsNothing);
      await prompt(id);
      expect(library.commits, 0);
      await t.tap(find.text('Annuler'));
      await t.pumpAndSettle();
      expect(library.commits, 0);
      final previous = auth.state;
      await prompt(id);
      auth.state = const AuthInitial();
      await t.tap(find.text('Terminer'));
      await t.pumpAndSettle();
      expect(library.commits, 0);
      auth.state = previous;
      await prompt(id);
      log.fixes.last[5] = 1200;
      await t.tap(find.text('Terminer'));
      await t.pumpAndSettle();
      expect(library.commits, 0);
      log.fixes.last[5] = 0;
      await prompt(id);
      await t.tap(find.text('Terminer'));
      await t.pumpAndSettle();
      expect(library.commits, 1);
      expect(library.committed, same(log));
      await RideService.stopRecording(id);
      expect(RideService.ownsRecording(id), isFalse);
      expect(calls.last.method, 'localStop');
      messenger.setMockMethodCallHandler(ride, null);
      await t.pumpWidget(const SizedBox());
    },
  );
}
