import 'dart:async';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

/// The Android foreground service has independent owners for the journal and
/// for guidance. An old callback cannot stop a later ride or its recording.
class RideService {
  static const _channel = MethodChannel('com.hollybike/guide_service');
  static int _counter = 0;
  static String _id() =>
      '${DateTime.now().microsecondsSinceEpoch}-${++_counter}';
  static RideService? _owner;
  static String? _recording;

  static bool ownsRecording(String id) => _recording == id;

  /// Push journal totals on the existing write cadence, never the independent
  /// high-frequency guidance stream.
  static Future<void> updateRecording(Map<String, Object> metrics) async {
    final id = _recording;
    if (id == null) return;
    try {
      await _channel.invokeMethod<bool>('localUpdate', {'id': id, ...metrics});
    } on PlatformException {
      // Notification failure must not stop writing the private journal.
    } on MissingPluginException {
      // Host detached.
    }
  }

  final void Function(String) action;
  final _positions = StreamController<Position>.broadcast();
  Stream<Position> get positions => _positions.stream;
  RideService(this.action);

  String? _session;
  bool active = false;
  bool shared = false;

  /// Keep the local GPS stream in the same foreground service as guidance.
  /// Acquire on listen, so a failed journal open cannot leave a service behind.
  static Stream<Position> recording(
    Stream<Position> Function() stream, {
    required bool personal,
  }) async* {
    final id = _id();
    try {
      final result = await _channel
          .invokeMethod<String>('localStart', {
            'id': id,
            'local': true,
            'personal': personal,
          })
          .timeout(const Duration(seconds: 6));
      if (result != 'active') throw StateError('Service GPS indisponible');
      _recording = id;
      yield* stream();
    } finally {
      if (_recording == id) _recording = null;
      await _release(id, 'localStop');
    }
  }

  static Future<void> _release(String id, String method) async {
    try {
      await _channel.invokeMethod<bool>(method, {'id': id});
    } on PlatformException {
      // The service also releases its UI owners on engine destruction.
    } on MissingPluginException {
      // Host detached.
    }
  }

  Future<bool> start(Map<String, Object?> frame) async {
    if (active) return true;
    _owner?.stop();
    _owner = this;
    final id = _session = _id();
    _channel.setMethodCallHandler(_handle);
    String? result;
    try {
      result = await _channel
          .invokeMethod<String>('start', {'id': id, 'frame': frame})
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      // Continue foreground-only if the OS refused the service.
    }
    if (_session != id) return false;
    if (result != 'active' && result != 'shared') {
      stop();
      return false;
    }
    shared = result == 'shared';
    return active = true;
  }

  Future<void> update(Map<String, Object?> frame) async {
    final id = _session;
    if (!active || id == null) return;
    try {
      final accepted = await _channel.invokeMethod<bool>('update', {
        'id': id,
        'frame': frame,
      });
      if (accepted == true) return;
    } catch (_) {
      // Surface a revoked permission or lost foreground service to the page.
    }
    if (_session == id) action('expired');
  }

  Future<void> _handle(MethodCall call) async {
    final args = call.arguments;
    if (_session == null || args is! Map || args['id'] != _session) return;
    if (call.method == 'fix') {
      final raw = args['data'];
      if (!shared || raw is! Map) return;
      if (raw['ts'] is! int || raw['lat'] is! num || raw['lng'] is! num) return;
      double value(String key, double fallback) =>
          raw[key] is num ? (raw[key] as num).toDouble() : fallback;
      _positions.add(
        Position(
          latitude: value('lat', double.nan),
          longitude: value('lng', double.nan),
          timestamp: DateTime.fromMillisecondsSinceEpoch(raw['ts'] as int),
          accuracy: value('accuracy', double.infinity),
          speed: value('speed', -1),
          heading: value('heading', -1),
          altitude: 0,
          altitudeAccuracy: 0,
          speedAccuracy: 0,
          headingAccuracy: 0,
        ),
      );
      return;
    }
    if (call.method == 'shared' || call.method == 'standalone') {
      if (shared == (call.method == 'shared')) return;
      shared = !shared;
    }
    action(call.method);
  }

  void stop() {
    final id = _session;
    _session = null;
    active = shared = false;
    if (_owner == this) {
      _owner = null;
      _channel.setMethodCallHandler(null);
    }
    if (id != null) unawaited(_release(id, 'stop'));
  }

  void dispose() {
    stop();
    unawaited(_positions.close());
  }
}
