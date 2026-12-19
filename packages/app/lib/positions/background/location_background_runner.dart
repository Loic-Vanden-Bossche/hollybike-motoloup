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
  final MyPositionServiceRepository _positionRepository =
      MyPositionServiceRepository();

  StreamSubscription<Position>? _positionSubscription;

  // Cumulative distance tracking — reset on each new tracking session.
  double _totalDistanceMeters = 0.0;
  Position? _lastPosition;

  Future<void> initialize() async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();

    _locChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case _methodStart:
          final args = _parseStartArgs(call.arguments);
          await _startStream(
            token: args.token,
            host: args.host,
            eventId: args.eventId,
            refreshToken: args.refreshToken,
            deviceId: args.deviceId,
          );
          return;
        case _methodStop:
          await _stopStream();
          return;
        default:
          throw MissingPluginException('Unsupported method: ${call.method}');
      }
    });
  }

  Future<void> _startStream({
    required String token,
    required String host,
    required String eventId,
    required String refreshToken,
    required String deviceId,
  }) async {
    await AppNotifications.init();

    _totalDistanceMeters = 0.0;
    _lastPosition = null;

    final settings = AndroidSettings(
      // Use Android's provider even when the Play Services client is unavailable.
      forceLocationManager: true,
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      intervalDuration: Duration(seconds: 5),
    );

    await _positionSubscription?.cancel();
    await _positionRepository.init(
      token,
      host,
      eventId,
      refreshToken: refreshToken,
      deviceId: deviceId,
    );

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: settings).listen(
          (position) async {
            await _positionRepository.callback(position);
            if (!_positionRepository.recording) {
              await _positionSubscription?.cancel();
              await _locChannel.invokeMethod('recordingFailed');
              return;
            }

            // Accumulate distance from the previous fix.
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

            // Update the foreground service notification with live metrics.
            final speedKmh = max(0.0, position.speed) * 3.6;
            final distanceKm = _totalDistanceMeters / 1000.0;
            try {
              await _locChannel.invokeMethod(_methodUpdateNotification, {
                'speed': speedKmh,
                'distance': distanceKm,
              });
            } catch (_) {
              // Best effort — Kotlin service may not be ready yet.
            }

            // Forward raw position to the UI isolate.
            try {
              await _locChannel.invokeMethod(_methodPosition, {
                'lat': position.latitude,
                'lng': position.longitude,
                'ts': position.timestamp.toIso8601String(),
                'accuracy': position.accuracy,
              });
            } catch (_) {
              // UI isolate may be gone; forwarding is best effort only.
            }
          },
          onError: (_) {
            // Service keeps running; repository handles retry internally.
          },
        );
  }

  Future<void> _stopStream() async {
    await _positionSubscription?.cancel();
    await _positionRepository.dispose();
    _positionSubscription = null;
    _totalDistanceMeters = 0.0;
    _lastPosition = null;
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
    required this.token,
    required this.host,
    required this.eventId,
    required this.refreshToken,
    required this.deviceId,
  });

  final String token;
  final String host;
  final String eventId;
  final String refreshToken;
  final String deviceId;
}
