import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/positions/background/ride_service.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'crew_watch_test.dart' as club;
import 'event/visual_helpers.dart';
import 'navigation_test.dart' show journey, p;

class _Roster extends Fake implements RideGroupApi {
  int reads = 0;
  @override
  void close() {}

  @override
  Future<RideGroup> request([Map<String, dynamic>? change]) async {
    expect(change, isNull);
    reads++;
    return club.group(100);
  }
}

Position _fix(
  int east,
  int north, {
  double heading = 0,
  double speed = 12,
  DateTime? at,
}) {
  final point = p(east, north);
  return Position(
    latitude: point.y,
    longitude: point.x,
    timestamp: at ?? DateTime.now(),
    accuracy: 3,
    altitude: 0,
    altitudeAccuracy: 1,
    heading: heading,
    headingAccuracy: 1,
    speed: speed,
    speedAccuracy: .2,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  const ride = MethodChannel('com.hollybike/guide_service');
  const voice = MethodChannel('com.hollybike/guidance');
  const display = MethodChannel('com.hollybike/ride_display');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late StreamController<Position> input;
  final calls = <MethodCall>[];
  final audio = <MethodCall>[];
  final awake = <bool>[];
  var shared = false, enabled = true, busy = false, installed = true;
  late DateTime now;

  Iterable<MethodCall> named(String method) =>
      calls.where((c) => c.method == method);
  String id(String method) => named(method).last.arguments['id'] as String;
  Map getFrame() =>
      named('update').map((c) => c.arguments['frame']).whereType<Map>().last;
  Future<void> send(String event, {String? owner, Map? data}) =>
      messenger.handlePlatformMessage(
        ride.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(event, {'id': owner ?? id('start'), 'data': data}),
        ),
        (_) {},
      );

  setUp(() {
    input = StreamController<Position>.broadcast(sync: true);
    shared = busy = false;
    enabled = installed = true;
    now = DateTime.now();
    calls.clear();
    audio.clear();
    awake.clear();
    messenger.setMockMethodCallHandler(ride, (call) async {
      calls.add(call);
      return switch (call.method) {
        'start' => shared ? 'shared' : 'active',
        'localStart' => 'active',
        'update' => enabled,
        _ => true,
      };
    });
    messenger.setMockMethodCallHandler(voice, (call) async {
      audio.add(call);
      if (call.method == 'prepare') return installed;
      if (call.method == 'speak' && busy) return 'busy';
      return true;
    });
    messenger.setMockMethodCallHandler(display, (call) async {
      awake.add(call.arguments as bool);
      return null;
    });
  });
  tearDown(() async {
    for (final channel in [ride, voice, display]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    await input.close();
  });

  Future<void> open(
    WidgetTester t, {
    bool allow = true,
    bool background = true,
    CrewWatch? crew,
    Future<bool> Function(bool)? authorize,
  }) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final key = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        navigatorKey: key,
        home: const Scaffold(body: Text('Balade')),
      ),
    );
    unawaited(
      key.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) => GuidancePage(
            title: 'Les Bauges',
            route: journey().original,
            crew: crew,
            clock: () => now,
            positions: input.stream,
            options: GuideOptions(background: background),
            authorize: authorize ?? (_) async => allow,
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    if (authorize == null) expect(input.hasListener, isTrue);
  }

  Future<void> visible(WidgetTester t, bool value) async {
    t.binding.handleAppLifecycleStateChanged(
      value ? AppLifecycleState.resumed : AppLifecycleState.paused,
    );
    await t.pump();
  }

  testWidgets(
    'Android Auto follows the current owner and stops guidance only',
    (t) async {
      await open(t);
      await visible(t, false);
      await send('autoOn', owner: 'expired-id');
      expect(named('update'), isEmpty);
      await send('autoOn');
      // The independent fuel state does not repaint the phone notification.
      final fuel = named('update').last.arguments as Map;
      expect(fuel['fuel']['status'], 'idle');
      expect(fuel, isNot(contains('frame')));
      expect(getFrame()['auto']['route'], isNotEmpty);
      input.add(_fix(0, 60, at: now));
      await t.pump();
      expect(getFrame()['auto']['turn'], 'Tournez à droite');
      now = now.add(const Duration(seconds: 1));
      input.add(_fix(0, 70, at: now));
      await t.pump();
      final update = named('update').last.arguments as Map;
      expect(update, isNot(contains('frame')));
      expect(update['auto']['turnMeters'], closeTo(230, .1));
      expect(update['auto'], isNot(contains('route')));
      await send('autoOff');
      await send('autoOn');
      expect(getFrame()['auto']['route'], isNotEmpty);
      await send('autoStop', owner: 'expired-id');
      expect(named('stop'), isEmpty);
      await send('autoStop');
      await visible(t, true);
      await t.pumpAndSettle();
      expect(input.hasListener, isFalse);
      expect(named('stop'), hasLength(1));
      expect(named('localStop'), isEmpty);
      expect(find.text('Balade'), findsOneWidget);
    },
  );

  testWidgets(
    'locked screen keeps GPS and audio, ignores old actions and ends only guidance',
    (t) async {
      await open(t);
      expect(awake.last, isTrue);
      expect(named('start'), hasLength(1));
      await visible(t, false);
      expect(awake.last, isFalse);
      expect(input.hasListener, isTrue);
      await send('confirmEnd', owner: 'expired-id');
      expect(named('stop'), isEmpty);
      await send('voice');
      await t.pump();
      input.add(_fix(0, 150));
      await t.pump();
      expect(getFrame()['title'], contains('droite'));
      expect(getFrame()['voice'], isTrue);
      expect(getFrame().toString(), isNot(contains('D 912')));
      expect(audio.last.arguments, contains('D 912'));
      await send('repeat');
      await t.pump();
      expect(
        audio.where((c) => c.arguments.toString().contains('D 912')),
        hasLength(2),
      );
      await send('voice');
      await t.pump();
      expect(getFrame()['voice'], isFalse);
      expect(audio.last.method, 'stop');
      await send('confirmEnd');
      await visible(t, true);
      await t.pump();
      expect(find.text('Quitter le guidage ?'), findsNothing);
      expect(named('stop'), isEmpty);
      now = now.add(const Duration(seconds: 2));
      input.add(_fix(0, 150, at: now, speed: 0));
      await t.pump();
      await send('confirmEnd');
      await t.pumpAndSettle();
      expect(find.text('Quitter le guidage ?'), findsOneWidget);
      await t.tap(find.text('Arrêter le guidage'));
      await t.pumpAndSettle();
      expect(input.hasListener, isFalse);
      expect(id('stop'), id('start'));
      expect(named('localStop'), isEmpty);
      await visible(t, true);
      await t.pumpAndSettle();
      expect(find.text('Balade'), findsOneWidget);
      expect(named('stop'), hasLength(1));
    },
  );

  testWidgets(
    'arrival releases the notification and GPS and keeps the finish panel',
    (t) async {
      await open(t);
      input.add(_fix(899, 700, heading: 90));
      await t.pump();
      expect(getFrame()['title'], 'Vous êtes arrivé');
      await t.pump(const Duration(seconds: 13));
      await t.pumpAndSettle();
      expect(named('stop'), hasLength(1));
      expect(input.hasListener, isFalse);
      expect(find.text('Arrivé'), findsOneWidget);
      expect(find.text('Recherche du GPS'), findsNothing);
      expect(awake.last, isFalse);
    },
  );

  for (final allow in [true, false]) {
    testWidgets('foreground fallback when ${allow ? 'disabled' : 'denied'}', (
      t,
    ) async {
      await open(t, allow: allow, background: !allow);
      expect(named('start'), isEmpty);
      expect(
        find.textContaining('Guidage limité'),
        allow ? findsNothing : findsOneWidget,
      );
      await visible(t, false);
      expect(input.hasListener, isFalse);
      await visible(t, true);
      expect(input.hasListener, isTrue);
      expect(named('start'), isEmpty);
    });
  }

  testWidgets(
    'revoked notifications drop guidance while locked and resume in foreground',
    (t) async {
      await open(t);
      await visible(t, false);
      enabled = false;
      input.add(_fix(0, 150));
      await t.pump();
      expect(input.hasListener, isFalse);
      expect(named('stop'), hasLength(1));
      enabled = true;
      await visible(t, true);
      expect(input.hasListener, isTrue);
      expect(named('start'), hasLength(2));
      expect(id('stop'), isNot(id('start')));
      await t.pump();
      expect(
        t.widget<GuidePanel>(find.byType(GuidePanel)).session.awaitingFix,
        isTrue,
      );
    },
  );

  testWidgets(
    'a system permission dialog can pause and resume without a duplicate start',
    (t) async {
      final granted = Completer<bool>();
      final requests = <bool>[];
      await open(
        t,
        authorize: (ask) {
          requests.add(ask);
          return granted.future;
        },
      );
      await visible(t, false);
      await visible(t, true);
      expect(input.hasListener, isFalse);
      granted.complete(true);
      await t.pump();
      expect(requests, [true]);
      expect(named('start'), hasLength(1));
      expect(input.hasListener, isTrue);
    },
  );

  testWidgets(
    'a locked ride retains one group observer and removes alerts on withdrawal',
    (t) async {
      final roster = _Roster();
      final crew = CrewWatch(roster, 1, () => null);
      addTearDown(crew.dispose);
      crew.startRide();
      await open(t, crew: crew);
      input.add(_fix(0, 150));
      crew.endRide();
      await visible(t, false);
      expect(crew.guiding, isTrue);
      expect(roster.reads, 1);
      crew.update(club.group(101, signals: const {3: ('fuel', 100)}));
      await t.pump();
      expect(getFrame()['alert'], contains('essence'));
      expect(getFrame().toString(), isNot(contains('Camille')));
      crew.update(club.group(102, left: true));
      await t.pump();
      expect(getFrame()['alert'], isNull);
      // While backgrounded, service expiry must invalidate the last roster.
      await send('expired');
      await t.pump();
      expect(crew.guiding, isFalse);
      expect(crew.available, isFalse);
      await visible(t, true);
      await t.pumpAndSettle();
    },
  );

  testWidgets(
    'temporary audio focus denial does not permanently mute the intercom',
    (t) async {
      await open(t);
      input.add(_fix(0, 150, at: now));
      await t.pump();
      busy = true;
      await send('voice');
      await t.pump();
      expect(getFrame()['voice'], isTrue);
      expect(audio.last.arguments, contains('D 912'));
      expect(t.widget<GuidePanel>(find.byType(GuidePanel)).voice, isTrue);
      busy = false;
      now = now.add(const Duration(seconds: 3));
      input.add(_fix(0, 180, at: now));
      await t.pump();
      expect(audio.where((c) => c.method == 'speak'), hasLength(1));
      now = now.add(const Duration(seconds: 3));
      input.add(_fix(0, 200, at: now));
      await t.pump();
      expect(audio.last.arguments, contains('100 mètres'));
      expect(audio.where((c) => c.method == 'speak'), hasLength(2));
    },
  );

  testWidgets(
    'a tunnel removes the stale cue and blocks its replay until a fresh fix',
    (t) async {
      await open(t);
      input.add(_fix(0, 150, at: now));
      await visible(t, false);
      now = now.add(const Duration(seconds: 12));
      await t.pump(const Duration(seconds: 12));
      expect(getFrame()['title'], 'Signal GPS perdu');
      await send('repeat');
      await t.pump();
      expect(audio.where((c) => c.method == 'speak'), isEmpty);
      input.add(_fix(0, 200, at: now));
      await t.pump();
      expect(getFrame()['title'], contains('droite'));
      await send('repeat');
      await t.pump();
      expect(audio.last.arguments, contains('100 mètres'));
      expect(getFrame()['voice'], isFalse);
      await visible(t, true);
    },
  );

  testWidgets(
    'a missing French voice is visible in the notification and recoverable',
    (t) async {
      await open(t);
      installed = false;
      await visible(t, false);
      await send('voice');
      await t.pump();
      expect(getFrame()['audioIssue'], contains('Voix française'));
      expect(getFrame()['voice'], isFalse);
      installed = true;
      await send('voice');
      await t.pump();
      expect(getFrame()['audioIssue'], isNull);
      expect(getFrame()['voice'], isTrue);
      await visible(t, true);
    },
  );

  test(
    'shared fixes and local recording are scoped to distinct owners',
    () async {
      final log = await RideService.bindRecording(
        {'personal': true},
        sample: (_) {},
        written: (_) {},
        failed: () => fail('failed'),
      );
      expect(RideService.ownsRecording(log), isTrue);
      expect(input.hasListener, isFalse);
      final actions = <String>[];
      final guide = RideService(actions.add);
      addTearDown(guide.dispose);
      expect(await guide.start({}), isTrue);
      expect(guide.shared, isFalse);
      expect(id('localStart'), isNot(id('start')));
      guide.stop();
      expect(RideService.ownsRecording(log), isTrue);
      expect(named('localStop'), isEmpty);
      await RideService.stopRecording(log);
      expect(id('localStop'), id('localStart'));
      expect(input.hasListener, isFalse);

      shared = true;
      expect(await guide.start({}), isTrue);
      expect(guide.shared, isTrue);
      final fixes = <Position>[];
      final sub = guide.positions.listen(fixes.add);
      const raw = {'ts': 1234, 'lat': 46.5, 'lng': 5, 'speed': 16};
      await send('fix', owner: id('stop'), data: raw);
      await send('fix', data: raw);
      await send('standalone');
      await send('fix', data: raw);
      await Future<void>.delayed(Duration.zero);
      expect(fixes.single.latitude, 46.5);
      expect(fixes.single.speed, 16);
      expect(actions, ['standalone']);
      expect(guide.shared, isFalse);
      await sub.cancel();
    },
  );
}
