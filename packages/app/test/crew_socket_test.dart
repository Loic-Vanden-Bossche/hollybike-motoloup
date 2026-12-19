import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/group/crew_tracker.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_state.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/user/types/minimal_user.dart';

import 'crew_watch_test.dart' as fixture show fix, group;

class _Account extends Fake implements AuthPersistence {
  final AuthSession session;
  _Account(String host)
    : session = AuthSession(
        token: '',
        refreshToken: '',
        deviceId: 'demo',
        host: host,
        email: 'rider@example.invalid',
      );
  @override
  Future<AuthSession?> get currentSession async => session;
  @override
  Future<AuthSession?> find(SessionKey key) async => session;
  @override
  Future<AuthSession> fresh(AuthSession session) async => session;
}

class _Profiles extends Fake implements ProfileRepository {
  @override
  MinimalUser getUserById(
    int id,
    AuthSession currentSession, {
    bool isForce = false,
  }) => MinimalUser.empty().copyWith(id: id);
}

void main() {
  test('the event websocket forgets a withdrawn rider and reconnects cleanly after signal loss', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final host = 'http://127.0.0.1:${server.port}';
    final account = _Account(host);
    final client = DioClient(host: host);
    final watch = CrewWatch(RideGroupApi(client, 42), 1, () => null);
    final people = UserPositionsBloc(
      authPersistence: account,
      profileRepository: _Profiles(),
      canSeeUserPositions: true,
      crew: watch,
    );
    const channel = 'event/42';
    String frame(Map data) => jsonEncode({'channel': channel, 'data': data});
    final sockets = <WebSocket>[];
    final listening = server.listen((request) async {
      expect(request.uri.path, '/api/connect');
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      socket.listen((data) {
        expect(jsonDecode(data)['channel'], channel);
        socket.add(frame({'type': 'subscribed', 'subscribed': true}));
      });
    });
    addTearDown(() async {
      await people.close();
      for (final socket in sockets) {
        await socket.close();
      }
      await listening.cancel();
      await server.close(force: true);
      client.dio.close();
    });
    Future<UserPositionsState> next(bool Function(UserPositionsState s) test) =>
        people.stream.firstWhere(test).timeout(const Duration(seconds: 9));
    final ready = next((s) => s is UserPositionsInitialized);
    people.add(const SubscribeToUserPositions(eventId: 42));
    await ready;
    expect(watch.connected, isTrue);
    Future<void> send(int t) async {
      watch.update(fixture.group(t));
      final p = fixture.fix(3, t, speed: 0);
      final received = next((s) => s.userPositions.firstOrNull?.time == p.time);
      sockets.last.add(frame(p.toJson()));
      await received;
      watch.tick();
    }

    for (var t = 0; t <= 120; t += 15) {
      await send(t);
    }
    expect(watch.report!.notices.single.concern, Concern.stopped);
    final removed = next(
      (s) => s is UserPositionsUpdated && s.userPositions.isEmpty,
    );
    sockets.single.add(
      frame({'type': 'stop-receive-user-position', 'user': 3}),
    );
    await removed;
    expect(watch.report!.notices, isEmpty);
    await send(125);
    expect(watch.report!.notices, isEmpty);
    final lost = next((s) => s is UserPositionsError);
    final recovered = next((s) => s is UserPositionsInitialized);
    await sockets.single.close();
    expect((await lost).userPositions, isEmpty);
    expect(watch.connected, isFalse);
    await recovered;
    expect(watch.connected, isTrue);
    expect(sockets, hasLength(2));
    await send(130);
    expect(watch.report!.notices, isEmpty);
  });
}
