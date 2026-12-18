/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:math' as math;

import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/types/expired_session_exception.dart';
import 'package:hollybike/shared/types/json_map.dart';
import 'package:hollybike/shared/websocket/send/websocket_stop_send_position.dart';
import 'package:hollybike/shared/websocket/websocket_message.dart';

import 'recieve/websocket_error.dart';
import 'recieve/websocket_receive_position.dart';
import 'recieve/websocket_stop_receive_position.dart';
import 'recieve/websocket_subscribed.dart';
import 'send/websocket_send_position.dart';
import 'send/websocket_subscribe.dart';

class WebsocketClient {
  AuthSession session;
  final AuthPersistence authPersistence;

  WebSocket? _client;

  WebsocketClient({required this.session, required this.authPersistence});

  Future<WebsocketClient> connect() async {
    math.Random r = math.Random();
    String key = base64.encode(List<int>.generate(8, (_) => r.nextInt(256)));

    HttpClient client = HttpClient();
    HttpClientRequest request = await client.getUrl(
      Uri.parse('${session.host}/api/connect'),
    );
    request.headers.add('Connection', 'upgrade');
    request.headers.add('Upgrade', 'websocket');
    request.headers.add('sec-websocket-version', '13');
    request.headers.add('sec-websocket-key', key);

    HttpClientResponse response = await request.close();
    Socket socket = await response.detachSocket();

    final ws = WebSocket.fromUpgradedSocket(socket, serverSide: false);

    _client = ws;

    return this;
  }

  void pingInterval(int seconds) {
    _client?.pingInterval = Duration(seconds: seconds);
  }

  void onDisconnect(void Function() onDisconnect) {
    _client?.done.then((_) {
      onDisconnect();
    });
  }

  void _send(String message) {
    if (_client == null) {
      log('Trying to send message to a closed connection.');
      return;
    }

    _client?.add(message);
  }

  void close() {
    _client?.close();
  }

  WebsocketMessage parseMessage(String data) {
    return WebsocketMessage.fromJson(jsonDecode(data), (rawJson) {
      final json = rawJson as JsonMap;
      switch (json['type']) {
        case 'subscribed':
          return WebsocketSubscribed.fromJson(json);
        case 'receive-user-position':
          return WebsocketReceivePosition.fromJson(json);
        case 'stop-receive-user-position':
          return WebsocketStopReceivePosition.fromJson(json);
        case 'error':
          return WebsocketError.fromJson(json);
      }

      throw Exception('Unknown message type: ${json['type']}');
    });
  }

  Stream<WebsocketMessage> get stream {
    return _client!.asBroadcastStream().map((event) {
      return parseMessage(event);
    });
  }

  void listen(void Function(WebsocketMessage) onData) {
    _client?.listen((data) {
      try {
        onData(parseMessage(data));
      } catch (e) {
        log('Error parsing message: $e', name: 'WebsocketClient.listen');
      }
    });
  }

  Future<void> subscribe(String channel) async {
    log('Subscribing to channel: $channel', name: 'WebsocketClient.subscribe');
    try {
      final latest = await authPersistence.find(session.key);
      if (latest == null) throw ExpiredSessionException(session);
      session = await authPersistence.fresh(latest);
      _sendMessage(channel, WebsocketSubscribe(token: session.token));
    } catch (_) {
      close();
      rethrow;
    }
  }

  Future<void> renewSessionIfPossible() async {
    session = await authPersistence.renew(session);
  }

  void sendUserPosition(String channel, WebsocketSendPosition position) {
    log(
      'Sending user position: ${position.latitude}, ${position.longitude}, ${position.altitude}, ${position.time}, ${position.speed}',
      name: 'WebsocketClient.sendUserPosition',
    );
    _sendMessage(channel, position);
  }

  void stopSendPositions(String channel) {
    log(
      'Stop sending user position',
      name: 'WebsocketClient.stopSendPositions',
    );
    _sendMessage(channel, const WebsocketStopSendPosition());
  }

  void _sendMessage(String channel, WebsocketBody data) {
    _send(jsonEncode({'channel': channel, 'data': data.toJson()}));
  }
}
