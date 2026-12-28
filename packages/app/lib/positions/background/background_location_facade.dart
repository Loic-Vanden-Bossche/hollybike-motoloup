import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/notification/permission.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/types/auth_session.dart';
import '../../offline/pack.dart' show accountFolder;
import 'background_location_shim.dart';

class BackgroundLocationFacade {
  static bool localRecording = false;
  static const _fgsControl = MethodChannel('com.hollybike/fgs_control');
  static const _uiBridge = MethodChannel('com.hollybike/location_bridge');
  static const _prefsKeyEventId = 'tracking_event_id';
  static const _methodPosition = 'position';

  final StreamController<void> _positionEvents =
      StreamController<void>.broadcast();

  void Function()? onFailure;
  ({double lng, double lat, DateTime time})? lastFix;

  BackgroundLocationFacade() {
    _uiBridge.setMethodCallHandler((call) async {
      if (call.method == 'recordingFailed') {
        lastFix = null;
        onFailure?.call();
        return null;
      }
      if (call.method == _methodPosition && !_positionEvents.isClosed) {
        final args = call.arguments;
        if (args is Map &&
            args['lat'] is num &&
            args['lng'] is num &&
            (args['accuracy'] as num? ?? 0) < 150) {
          final time = DateTime.tryParse(args['ts']?.toString() ?? '');
          if (time != null) {
            lastFix = (
              lng: (args['lng'] as num).toDouble(),
              lat: (args['lat'] as num).toDouble(),
              time: time,
            );
          }
        }
        _positionEvents.add(null);
      }
      return null;
    });
  }

  BackgroundServiceShim get backgroundService => BackgroundServiceShim(this);

  Stream<void> getPositionStream() => _positionEvents.stream;

  Future<void> start(
    int eventId,
    AuthSession session, {
    Future<void> Function()? beforeStart,
  }) async {
    if (localRecording) throw StateError("GPS local en cours");
    await _ensureNotificationPermission();
    await _ensureForegroundLocationPermission();
    await _ensureLocationServicesEnabled();
    await beforeStart?.call();
    if (localRecording) throw StateError('GPS local en cours');

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefsKeyEventId, eventId);

    await _fgsControl.invokeMethod('startLocation', {
      'account': accountFolder(session.key),
      'token': session.token,
      'host': session.host,
      'refreshToken': session.refreshToken,
      'deviceId': session.deviceId,
      'eventId': eventId,
    });
    // Android may still be resuming the activity after a permission dialog.
    if (!await _waitForService(true)) {
      await stop(); // Cancel a pending start too. Never start tracking later.
      throw TimeoutException('Tracking service did not start');
    }
  }

  Future<void> stop() async {
    lastFix = null;
    await _fgsControl
        .invokeMethod<void>('stopLocation')
        .timeout(const Duration(seconds: 8));
    if (!await _waitForService(false)) {
      throw TimeoutException('Tracking service did not stop');
    }
  }

  Future<bool> _waitForService(bool expected) async {
    for (var attempt = 0; attempt < 50; attempt++) {
      if (await isTrackingRunning() == expected) return true;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return await isTrackingRunning() == expected;
  }

  Future<bool> isTrackingRunning() async {
    return await _fgsControl.invokeMethod<bool>('isTracking') ?? false;
  }

  Future<void> _ensureLocationServicesEnabled() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('Location services disabled');
    }
  }

  Future<void> _ensureForegroundLocationPermission() async {
    if (await Permission.locationWhenInUse.isGranted) return;

    final status = await Permission.locationWhenInUse.request();
    if (status.isPermanentlyDenied) {
      throw Exception(
        'Location permission permanently denied. Enable it in app settings.',
      );
    }

    if (!status.isGranted) {
      throw Exception('Foreground location permission denied');
    }
  }

  Future<void> _ensureNotificationPermission() async {
    if (!Platform.isAndroid) {
      return;
    }

    final status = await NotificationAccess.request();
    if (status.isGranted) {
      return;
    }

    if (status.isPermanentlyDenied) {
      throw Exception(
        'Notification permission permanently denied. Enable notifications in app settings.',
      );
    }

    throw Exception('Notification permission denied');
  }

  Future<void> dispose() async {
    await _positionEvents.close();
    _uiBridge.setMethodCallHandler(null);
  }
}
