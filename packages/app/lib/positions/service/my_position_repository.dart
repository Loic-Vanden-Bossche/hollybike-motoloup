/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import 'package:hollybike/offline/recording.dart';

import 'dart:developer';

import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_subscribed.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_error.dart';
import 'package:hollybike/shared/utils/exponential_backoff.dart';
import 'package:hollybike/shared/websocket/websocket_client.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../auth/types/auth_session.dart';
import '../../auth/types/expired_session_exception.dart';
import '../../shared/websocket/send/websocket_send_position.dart';
import 'ride_sharing.dart';

class MyPositionServiceRepository {
  static final MyPositionServiceRepository _instance =
      MyPositionServiceRepository._();

  MyPositionServiceRepository._();

  factory MyPositionServiceRepository() {
    return _instance;
  }

  final AuthPersistence _authPersistence = AuthPersistence.isolated(
    background: true,
  );
  WebsocketClient? _client;
  String _channel = '';
  bool _shouldRun = false;
  bool get recording => _shouldRun;
  RideSharing? _sharing;
  Timer? _sharingRetry;
  bool _sending = false;
  bool get connected => _client != null && _sending;
  List<List<int>> get recordedFixes => _journal?.fixes ?? const [];
  int _connectionGeneration = 0;
  final ExponentialBackoff _reconnectBackoff = ExponentialBackoff(
    baseDelay: const Duration(seconds: 2),
    maxDelay: const Duration(seconds: 60),
    maxJitterMilliseconds: 750,
  );

  String _accessToken = '';
  String _refreshToken = '';
  String _deviceId = '';
  String _host = '';
  String _email = '';
  int _eventId = -1;

  double accelerationX = 0;
  double accelerationY = 0;
  double accelerationZ = 0;

  Recording? _journal;
  Future<void> _writing = Future.value();
  bool _writeFailed = false;
  StreamSubscription<UserAccelerometerEvent>? _accelerometerSubscription;

  Future<void> init(
    String token,
    String host,
    String eventId, {
    String refreshToken = '',
    String deviceId = '',
  }) async {
    final parsedEventId = int.tryParse(eventId);
    if (parsedEventId == null) {
      log('Invalid eventId: $eventId', stackTrace: StackTrace.current);
      return;
    }

    await _writing;
    _writeFailed = false;
    _journal = null;
    _sharing = null;
    _sending = false;
    _email = '';
    _shouldRun = true;
    _connectionGeneration += 1;
    _reconnectBackoff.reset();
    final generation = _connectionGeneration;

    _accessToken = token;
    _refreshToken = refreshToken;
    _deviceId = deviceId;
    _host = host;
    _eventId = parsedEventId;
    _channel = 'event/$_eventId';

    await _syncCredentialsFromPersistence();
    if (!_shouldRun || generation != _connectionGeneration) return;
    final key = (host: _host, deviceId: _deviceId, email: _email.toLowerCase());
    final journal = await Recording.selected(key, parsedEventId);
    if (!_shouldRun || generation != _connectionGeneration) return;
    if (journal == null) {
      _stopRealtime();
      throw StateError('Journal GPS indisponible');
    }
    _journal = journal;
    _sharing = RideSharing(key, parsedEventId);
    // Location acquisition must not wait for a network handshake.
    unawaited(_attemptConnect(generation));

    await _accelerometerSubscription?.cancel();
    _accelerometerSubscription = userAccelerometerEventStream().listen((event) {
      accelerationX = event.x;
      accelerationY = event.y;
      accelerationZ = event.z;
    });
  }

  Future<void> _attemptConnect(int generation) async {
    if (!_shouldRun || generation != _connectionGeneration) {
      return;
    }

    try {
      await _syncCredentialsFromPersistence();
      await _listenAndSubscribe(generation);
    } on ExpiredSessionException {
      if (generation == _connectionGeneration) _stopRealtime();
    } catch (e) {
      log(
        'Error while connecting websocket: $e',
        stackTrace: StackTrace.current,
      );
      if (_shouldRun && generation == _connectionGeneration) {
        unawaited(_scheduleReconnect(generation));
      }
    }
  }

  Future<void> _scheduleReconnect(int generation) async {
    final delay = _reconnectBackoff.nextDelay();
    await Future.delayed(delay);
    if (!_shouldRun || generation != _connectionGeneration) {
      return;
    }

    log('Retrying websocket connection in ${delay.inSeconds}s');
    await _attemptConnect(generation);
  }

  Future<void> _listenAndSubscribe(int generation) async {
    if (!_shouldRun || generation != _connectionGeneration) {
      return;
    }

    final ws = await WebsocketClient(
      session: AuthSession(
        token: _accessToken,
        host: _host,
        deviceId: _deviceId,
        refreshToken: _refreshToken,
        email: _email,
      ),
      authPersistence: _authPersistence,
    ).connect();

    if (!_shouldRun || generation != _connectionGeneration) {
      ws.close();
      return;
    }
    final subscriptionReady = Completer<void>();
    var subscribedSuccessfully = false;

    ws.onDisconnect(() {
      if (!_shouldRun || generation != _connectionGeneration) {
        return;
      }

      // Connection failures before subscription are handled by _attemptConnect catch.
      // Only schedule reconnect here after a successful subscription.
      if (!subscribedSuccessfully) {
        _client = null;
        log('Websocket Disconnected');
        return;
      }

      log('Websocket Disconnected');
      _client = null;
      unawaited(_scheduleReconnect(generation));
    });

    ws.listen((message) async {
      if (!_shouldRun || generation != _connectionGeneration) {
        ws.close();
        return;
      }
      switch (message.data.type) {
        case 'subscribed':
          final subscribed = message.data as WebsocketSubscribed;

          if (subscribed.subscribed) {
            subscribedSuccessfully = true;
            _client = ws;
            _reconnectBackoff.reset();
            _syncCredentialsFromSession(ws.session);
            unawaited(_refreshSharing(ws));
            if (!subscriptionReady.isCompleted) {
              subscriptionReady.complete();
            }
            return;
          }

          if (!subscriptionReady.isCompleted) {
            subscriptionReady.completeError(Exception('Error: Not subscribed'));
          }
          ws.close();
          return;
        case 'error':
          final errorMessage = (message.data as WebsocketError).message;
          if (!subscriptionReady.isCompleted) {
            subscriptionReady.completeError(Exception(errorMessage));
          }

          if (_isAuthWebsocketError(errorMessage)) {
            log('Websocket auth error received: $errorMessage');
            try {
              await ws.renewSessionIfPossible();
              if (generation == _connectionGeneration) {
                _syncCredentialsFromSession(ws.session);
              }
            } on ExpiredSessionException {
              if (generation == _connectionGeneration) _stopRealtime();
            } catch (_) {
              // The reconnect loop retries temporary network failures.
            }
          }

          ws.close();
          return;
      }
    });

    await ws.subscribe(_channel);

    await subscriptionReady.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        ws.close();
        throw TimeoutException('Subscription timeout for channel $_channel');
      },
    );
  }

  Future<void> _refreshSharing(WebsocketClient ws) async {
    final sharing = _sharing;
    final journal = _journal;
    final owner = journal?.meta['owner'];
    if (_client != ws ||
        sharing == null ||
        journal == null ||
        owner is! int ||
        sharing.session != ws.session.key) {
      return;
    }
    _sharingRetry?.cancel();
    final client = DioClient(authPersistence: _authPersistence);
    try {
      final verified = await sharing.refresh(client, journal.filename, owner);
      if (!verified && _client == ws) {
        _sharingRetry = Timer(
          const Duration(seconds: 30),
          () => unawaited(_refreshSharing(ws)),
        );
      }
    } finally {
      client.dio.close(force: true);
    }
  }

  Future<void> dispose() async {
    await _writing;
    _client?.stopSendPositions(_channel);
    _stopRealtime();

    await _accelerometerSubscription?.cancel();
    _accelerometerSubscription = null;
    if (_writeFailed) throw StateError('Écriture GPS interrompue');
  }

  Future<void> callback(Position position) {
    final generation = _connectionGeneration;
    return _writing = _writing
        .then((_) async {
          if (!_shouldRun || _connectionGeneration != generation) return;
          final journal = _journal;
          if (journal == null || !await journal.append(position)) return;
          // Only a fresh fix may appear on the group's map. The complete journal
          // travels separately on explicit finish, even after a process restart.
          final sharing = _sharing;
          if (sharing == null || _client?.session.key != sharing.session) {
            return;
          }
          final allowed = await sharing.permits(
            journal.filename,
            position.timestamp,
          );
          if (!_shouldRun ||
              generation != _connectionGeneration ||
              _client?.session.key != sharing.session) {
            return;
          }
          try {
            if (allowed) {
              _sendLocation(position);
              _sending = true;
            } else if (_sending) {
              _sending = false;
              _client?.stopSendPositions(_channel);
            }
          } catch (_) {
            // A socket may close between the connectivity check and send.
            // Its disconnect listener reconnects. The fix is already durable.
          }
        })
        .catchError((Object error) {
          _writeFailed = true;
          log('GPS recording failed', name: 'MyPositionServiceRepository');
          _stopRealtime();
        });
  }

  void _sendLocation(Position location) {
    _client?.sendUserPosition(
      _channel,
      WebsocketSendPosition(
        latitude: keepFiveDigits(location.latitude),
        longitude: keepFiveDigits(location.longitude),
        altitude: keepFiveDigits(location.altitude),
        time: location.timestamp,
        speed: keepFiveDigits(location.speed),
        heading: location.heading,
        accelerationX: keepFiveDigits(accelerationX),
        accelerationY: keepFiveDigits(accelerationY),
        accelerationZ: keepFiveDigits(accelerationZ),
        speedAccuracy: keepFiveDigits(location.speedAccuracy),
        accuracy: keepFiveDigits(location.accuracy),
      ),
      recordedStep: _journal == null ? null : (_journal!.step ?? 0),
    );
  }

  Future<void> _syncCredentialsFromPersistence() async {
    if (_host.isEmpty || _deviceId.isEmpty) {
      return;
    }

    final persistedSession = await _authPersistence.getSessionByHostAndDevice(
      _host,
      _deviceId,
    );

    if (persistedSession == null) {
      _stopRealtime();
      return;
    }

    _syncCredentialsFromSession(persistedSession);
  }

  void _syncCredentialsFromSession(AuthSession session) {
    _accessToken = session.token;
    _refreshToken = session.refreshToken;
    _deviceId = session.deviceId;
    _host = session.host;
    _email = session.email;
  }

  bool _isAuthWebsocketError(String message) {
    return message == "Unauthorized websocket subscription";
  }

  void _stopRealtime() {
    _shouldRun = false;
    _connectionGeneration += 1;
    _reconnectBackoff.reset();
    _journal = null;
    _sharingRetry?.cancel();
    _sharing = null;
    _sending = false;
    _client?.close();
    _client = null;
  }
}

double keepFiveDigits(double value) {
  return double.parse(value.toStringAsFixed(5));
}
