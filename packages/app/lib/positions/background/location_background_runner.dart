import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/notification/background/app_notifications.dart';

import '../service/my_position_repository.dart';

class LocationBackgroundRunner {
  static const _locChannelName = 'com.hollybike/location_service';
  static const _methodStart = 'start';
  static const _methodStop = 'stop';
  static const _methodPosition = 'position';
  static const _methodUpdateNotification = 'updateNotification';

  final MethodChannel _locChannel = const MethodChannel(_locChannelName);
  final MyPositionServiceRepository _positionRepository;
  final Future<void> Function() _prepare;
  final int Function() _elapsed;

  LocationBackgroundRunner({
    MyPositionServiceRepository? repository,
    Future<void> Function()? prepare,
    int Function()? elapsed,
  }) : _positionRepository = repository ?? MyPositionServiceRepository(),
       _prepare = prepare ?? AppNotifications.init,
       _elapsed = elapsed ?? _clock();

  static int Function() _clock() {
    final timer = Stopwatch()..start();
    return () => timer.elapsedMilliseconds;
  }

  StreamSubscription<Position>? _positionSubscription;
  Future<void> _operations = Future.value();
  int _generation = 0;
  bool _running = false, _guiding = false, _fast = false, _writing = false;
  static const _recordInterval = Duration(seconds: 5);
  int? _lastWrite;
  double _totalDistanceMeters = 0.0;
  Position? _lastPosition;

  Future<void> initialize() async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    _locChannel.setMethodCallHandler(handle);
  }

  // Never overlap two Android providers. Invalidate callbacks immediately,
  // even when a previous initialization or stream cancellation is pending.
  Future<void> _enqueue(Future<void> Function() change) {
    final operation = _operations.then((_) => change());
    _operations = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> handle(MethodCall call) async {
    switch (call.method) {
      case _methodStart:
        final args = _parseStartArgs(call.arguments);
        final generation = ++_generation;
        _guiding = args.guiding;
        await _enqueue(() => _startStream(args, generation));
      case 'guidance':
        _guiding = call.arguments == true;
        final generation = _generation;
        await _enqueue(() async {
          if (!_running || generation != _generation || _fast == _guiding) {
            return;
          }
          try {
            await _listen(generation);
          } catch (_) {
            _failed(generation);
          }
        });
      case _methodStop:
        ++_generation;
        _guiding = false;
        await _enqueue(_stopStream);
      default:
        throw MissingPluginException('Unsupported method: ${call.method}');
    }
  }

  Future<void> _startStream(_StartArgs args, int generation) async {
    await _stopStream();
    if (generation != _generation) return;
    await _prepare();
    if (generation != _generation) return;
    _running = true;
    try {
      await _positionRepository.init(
        args.token,
        args.host,
        args.eventId,
        refreshToken: args.refreshToken,
        deviceId: args.deviceId,
      );
      if (generation != _generation) return;
      if (!_positionRepository.recording) {
        throw StateError('Journal GPS indisponible');
      }
      await _listen(generation);
    } catch (_) {
      await _stopStream();
      if (generation == _generation) rethrow;
    }
  }

  Future<void> _listen(int generation) async {
    final old = _positionSubscription;
    _positionSubscription = null;
    await old?.cancel();
    if (generation != _generation) return;
    _fast = _guiding;
    final settings = AndroidSettings(
      // Use Android's provider even when the Play Services client is unavailable.
      forceLocationManager: true,
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      intervalDuration: _fast ? const Duration(seconds: 1) : _recordInterval,
    );
    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: settings).listen(
          (position) => _sample(position, generation),
          onError: (Object _) {
            // A temporary provider error can be followed by a valid fix. The
            // navigation watchdog independently expires the previous sample.
          },
          onDone: () => _failed(generation),
        );
  }

  void _sample(Position position, int generation) {
    if (generation != _generation) return;
    if (_guiding) {
      // Local, high-frequency guidance must not wait for disk or the network.
      unawaited(
        _post('guideFix', {
          'lat': position.latitude,
          'lng': position.longitude,
          'ts': position.timestamp.millisecondsSinceEpoch,
          'accuracy': position.accuracy,
          'speed': position.speed,
          'heading': position.heading,
        }),
      );
    }

    // Keep the original shared cadence across stream restarts and batched fixes.
    // Use real elapsed time, not timestamps inside an Android location batch.
    final now = _elapsed();
    if (_writing ||
        _lastWrite != null &&
            now - _lastWrite! < _recordInterval.inMilliseconds) {
      return;
    }
    _lastWrite = now;
    _writing = true;
    unawaited(_record(position, generation));
  }

  Future<void> _record(Position position, int generation) async {
    try {
      await _positionRepository.callback(position);
      if (generation != _generation) return;
      if (!_positionRepository.recording) {
        _failed(generation);
        return;
      }

      final prev = _lastPosition;
      _lastPosition = position;
      if (prev != null) {
        _totalDistanceMeters += Geolocator.distanceBetween(
          prev.latitude,
          prev.longitude,
          position.latitude,
          position.longitude,
        );
      }
      unawaited(
        _post(_methodUpdateNotification, {
          'speed': max(0.0, position.speed) * 3.6,
          'distance': _totalDistanceMeters / 1000.0,
        }),
      );
      unawaited(
        _post(_methodPosition, {
          'lat': position.latitude,
          'lng': position.longitude,
          'ts': position.timestamp.toIso8601String(),
          'accuracy': position.accuracy,
        }),
      );
    } catch (_) {
      _failed(generation);
    } finally {
      if (generation == _generation) _writing = false;
    }
  }

  Future<void> _post(String method, [Map<String, Object>? data]) async {
    try {
      await _locChannel.invokeMethod<void>(method, data);
    } catch (_) {
      // An unavailable UI bridge must never interrupt the journal.
    }
  }

  void _failed(int generation) {
    if (generation != _generation) return;
    final failed = ++_generation;
    unawaited(
      _enqueue(() async {
        try {
          await _stopStream();
        } finally {
          if (failed == _generation) await _post('recordingFailed');
        }
      }),
    );
  }

  Future<void> _stopStream() async {
    final old = _positionSubscription;
    _positionSubscription = null;
    _totalDistanceMeters = 0.0;
    _lastWrite = null;
    _lastPosition = null;
    _writing = false;
    try {
      await old?.cancel();
    } finally {
      if (_running) {
        _running = false;
        await _positionRepository.dispose();
      }
    }
  }

  _StartArgs _parseStartArgs(dynamic arguments) {
    final map = arguments;
    if (map is! Map) {
      throw ArgumentError('Expected Map arguments for start');
    }

    final token = map['token']?.toString();
    final host = map['host']?.toString();
    final eventId = map['eventId']?.toString();
    final refreshToken = map['refreshToken']?.toString() ?? '';
    final deviceId = map['deviceId']?.toString() ?? '';

    if (_isBlank(token) || _isBlank(host) || _isBlank(eventId)) {
      throw ArgumentError('Missing token/host/eventId');
    }

    return _StartArgs(
      guiding: map['guiding'] == true,
      token: token!,
      host: host!,
      eventId: eventId!,
      refreshToken: refreshToken,
      deviceId: deviceId,
    );
  }

  bool _isBlank(String? value) => value == null || value.trim().isEmpty;
}

class _StartArgs {
  const _StartArgs({
    required this.guiding,
    required this.token,
    required this.host,
    required this.eventId,
    required this.refreshToken,
    required this.deviceId,
  });

  final bool guiding;
  final String token;
  final String host;
  final String eventId;
  final String refreshToken;
  final String deviceId;
}
