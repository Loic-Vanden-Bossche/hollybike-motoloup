import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auto/auto_crew.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_stop_receive_position.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_subscribed.dart';
import 'package:hollybike/shared/websocket/websocket_client.dart';
import 'package:hollybike/shared/websocket/websocket_message.dart';

import 'crew_watch_test.dart' as group show fix, time;
import 'navigation_test.dart' show fix, journey;
import 'ride_mode_test.dart' show liveDetails;

class _Auth extends Fake implements AuthPersistence {
  AuthSession? active = AuthSession(
    token: 'test',
    refreshToken: 'test',
    deviceId: 'phone',
    email: 'rider@example.test',
    host: 'https://club.test',
  );

  @override
  Future<AuthSession?> get currentSession async => active;
}

class _Socket extends Fake implements WebsocketClient {
  final messages = StreamController<WebsocketMessage>.broadcast(sync: true);
  String? channel;
  bool closed = false;

  @override
  Future<WebsocketClient> connect() async => this;
  @override
  void pingInterval(int seconds) {}
  @override
  Stream<WebsocketMessage> get stream => messages.stream;
  @override
  Future<void> subscribe(String channel) async {
    this.channel = channel;
    emit(const WebsocketSubscribed(subscribed: true));
  }

  void emit(WebsocketBody body, {String? topic}) =>
      messages.add(WebsocketMessage(channel: topic ?? channel!, data: body));
  @override
  void close() => closed = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Auth auth;
  late DioClient client;
  late _Socket socket;
  late Map<String, Object> identity;
  late List<RequestOptions> requests;

  setUp(() {
    auth = _Auth();
    client = DioClient(authPersistence: auth);
    socket = _Socket();
    requests = [];
    identity = {
      'network': true,
      'crewEnabled': true,
      'account': accountFolder(auth.active!.key),
      'event': 42,
      'crewSelf': 1,
    };
    client.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: request,
                data: {
                  'phase': 'Now',
                  'now': group.time(10),
                  'self': 1,
                  'start': group.time(0),
                  'members': [
                    for (int id = 1; id <= 3; id++)
                      {
                        'id': id,
                        'name': 'Rider $id',
                        'organizer': false,
                        'duty': 'rider',
                        'pace': id == 3 ? 'easy' : 'main',
                        'attendance': 'here',
                        if (id == 2) ...{
                          'signal': 'mechanical',
                          'reported': group.time(9),
                        },
                      },
                  ],
                },
              ),
            );
          },
        ),
      );
    addTearDown(() {
      client.dio.close(force: true);
      return socket.messages.close();
    });
  });
  AutoCrew? restore([Map updates = const {}]) => AutoCrew.restore(
    client,
    auth.active!.key,
    {...identity, ...updates},
    journey().original,
    create: (_) => socket,
  );

  test('restore only authorizes the scoped online crew', () {
    for (final rejected in [
      {'account': 'another'},
      {'simulation': true},
      {'network': false},
      {'crewEnabled': false},
      {'crewSelf': 0},
      {'event': null},
    ]) {
      expect(restore(rejected), isNull);
    }
    expect(requests, isEmpty);
  });

  test('private variants keep live riders only on the active club stage', () {
    final original = liveDetails();
    final event = original.copyWith(event: original.event.copyWith(id: 42));
    final key = auth.active!.key;
    expect(AutoCrew.variant(client, key, event, 1), isNull);
    expect(
      AutoCrew.variant(
        client,
        key,
        event.copyWith(callerParticipation: null),
        2,
      ),
      isNull,
    );
    final crew = AutoCrew.variant(client, key, event, 2)!;
    addTearDown(crew.dispose);
    expect(crew.self, event.callerParticipation!.userId);
    expect(crew.api.eventId, 42);
    expect(crew.restoredStage, isNull);
    final resumed = restore({'variant': true})!;
    addTearDown(resumed.dispose);
    expect(resumed.restoredStage, isNull);
    expect(requests, isEmpty);
  });

  testWidgets(
    'a restored guide only receives current event pilots and drops withdrawn data',
    (tester) async {
      final crew = restore()!..guidance(true);
      addTearDown(crew.dispose);
      await tester.pump(const Duration(milliseconds: 20));
      expect(requests.single.path, '/events/42/group');
      expect(socket.channel, 'event/42');
      expect(crew.connected, isTrue);
      expect(crew.signals.single.needsHelp, isTrue);
      var changes = 0;
      crew.addListener(() => changes++);
      socket.emit(group.fix(2, 10), topic: 'event/43');
      socket.emit(group.fix(3, 10));
      expect(crew.positions, isEmpty);
      socket.emit(group.fix(2, 10));
      await tester.pump(const Duration(milliseconds: 400));
      expect(changes, 1);
      expect(crew.positions.single.member.id, 2);
      socket.emit(
        const WebsocketStopReceivePosition(
          type: 'stop-receive-user-position',
          userId: 2,
        ),
      );
      expect(crew.positions, isEmpty);
      auth.active = null;
      await expectLater(crew.api.request(), throwsException);
      crew.invalidate();
      expect(crew.signals, isEmpty);
      expect(socket.closed, isTrue);
      expect(requests.single.method, 'GET');
      crew.guidance(false);
    },
  );

  testWidgets(
    'sending requires confirmed standstill and never includes GPS or a free text payload',
    (tester) async {
      final crew = restore()!..guidance(true);
      addTearDown(crew.dispose);
      await tester.pump(const Duration(milliseconds: 20));
      final session = journey();
      final signal = AutoSignal();
      void update(int t, {double speed = 0}) {
        expect(session.accept(fix(0, 20, t, speed: speed), t), isTrue);
        signal.accept(session, t);
      }

      update(1000);
      await signal.send(crew, 'autoSignal:fuel', session, 1000);
      expect(requests.length, 1);
      update(4200);
      await signal.send(crew, 'autoSignal:unknown', session, 4200);
      expect(requests.length, 1);
      late String result;
      final sent = signal
          .send(crew, 'autoSignal:fuel', session, 4200)
          .then((value) => result = value);
      await tester.pump(const Duration(milliseconds: 20));
      await sent;
      expect(result, 'Groupe prévenu');
      expect(requests.last.method, 'PATCH');
      expect(requests.last.data, {'action': 'signal', 'value': 'fuel'});
      for (final value in ['pause', 'ok', 'meet']) {
        final next = signal.send(crew, 'autoSignal:$value', session, 4200);
        await tester.pump(const Duration(milliseconds: 20));
        expect(await next, 'Groupe prévenu');
        expect(requests.last.data, {'action': 'signal', 'value': value});
      }
      await signal.send(crew, 'autoSignal:clear', session, 12000);
      update(13000, speed: 14);
      await signal.send(crew, 'autoSignal:mechanical', session, 13000);
      expect(requests.length, 5);
      crew.guidance(false);
    },
  );

  test(
    'simulation and hidden map never enable live tools or send signal actions',
    () async {
      for (final simulation in [true, false]) {
        final messages = <Map>[];
        final guide = ServiceGuide(
          'a',
          {
            ...identity,
            'simulation': simulation,
            ...GuideTransfer().save(
              journey(),
              GuideOptions(autoMap: simulation),
              false,
            ),
          },
          (method, data) async {
            messages.add(data);
          },
        );
        addTearDown(guide.dispose);
        await guide.action('autoOn');
        await guide.action('autoWeather');
        await guide.action('autoSignal:mechanical');
        await guide.action('autoFuel');
        expect(guide.snapshot()['weather'], false);
        expect(
          messages.any(
            (m) => m.containsKey('groupFeedback') || m.containsKey('fuel'),
          ),
          false,
        );
      }
    },
  );
}
