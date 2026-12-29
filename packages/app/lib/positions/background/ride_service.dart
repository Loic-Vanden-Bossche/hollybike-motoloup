import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

/// The Android foreground service has independent owners for the journal and
/// for guidance. An old callback cannot stop a later ride or its recording.
class RideService {
  static const _channel = MethodChannel('com.hollybike/guide_service');
  static String _id() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static RideService? _owner;
  static String? _recording;

  static bool ownsRecording(String id) => _recording == id;

  static const _local = MethodChannel('com.hollybike/local_recording');

  static Future<Map?> lookup(
    String method,
    String account, {
    String? id,
  }) async {
    try {
      return await _channel.invokeMapMethod(method, {
        'account': account,
        'id': ?id,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<String> bindRecording(
    Map<String, Object> journal, {
    String? existing,
    required void Function(Position) sample,
    required void Function(List<int>) written,
    required void Function() failed,
    void Function()? full,
  }) async {
    final id = existing ?? _id();
    if (_recording != null) throw StateError('Journal déjà ouvert');
    _recording = id;
    _local.setMethodCallHandler((call) async {
      final data = call.arguments;
      if (_recording != id || data is! Map || data['id'] != id) return;
      switch (call.method) {
        case 'localFix':
          sample(Position.fromMap(data['position']));
        case 'localWrite':
          written((data['fix'] as List).cast<int>());
        case 'localFailed':
          if (data['full'] == true && full != null) {
            full();
          } else {
            failed();
          }
      }
    });
    try {
      final result = await _channel
          .invokeMethod<String>(existing == null ? 'localStart' : 'localJoin', {
            'version': 1,
            'id': id,
            'local': true,
            ...journal,
          })
          .timeout(const Duration(seconds: 8));
      if (result != 'active') throw StateError('Service GPS indisponible');
      return id;
    } catch (_) {
      if (_recording == id) {
        _recording = null;
        _local.setMethodCallHandler(null);
      }
      if (existing == null) await _release(id, 'localStop');
      rethrow;
    }
  }

  static Future<void> stopRecording(String id) async {
    if (id != _recording) return;
    try {
      final flushed = await _channel
          .invokeMethod<bool>('localStop', {'id': id})
          .timeout(const Duration(seconds: 8));
      if (flushed != true) throw StateError('Sauvegarde GPS non confirmée');
    } finally {
      if (id == _recording) {
        _recording = null;
        _local.setMethodCallHandler(null);
      }
    }
  }

  void Function(String) action;
  final _positions = StreamController<Position>.broadcast();
  Stream<Position> get positions => _positions.stream;
  RideService(this.action);

  String? _session;
  bool active = false;
  bool shared = false;
  // Host callbacks can race with the start/takeGuide reply. Retain them
  // only for this ride until GuidancePage has installed its action handler.
  bool _projecting = false, _stoppedByAuto = false;
  bool get projecting => _projecting;
  bool get stoppedByAuto => _stoppedByAuto;

  static Future<void> _release(String id, String method) async {
    try {
      await _channel.invokeMethod<bool>(method, {'id': id});
    } on PlatformException {
      // The service also releases its UI owners on engine destruction.
    } on MissingPluginException {
      // Host detached.
    }
  }

  Future<Map?> rejoin(String id, String account) async {
    if (_owner != null) return null;
    _session = id;
    _owner = this;
    _channel.setMethodCallHandler(_handle);
    final data = await lookup('takeGuide', account, id: id);
    if (data?['id'] != id || _session != id) {
      _session = null;
      stop();
      return null;
    }
    active = shared = true;
    return data;
  }

  Future<bool> start(
    Map<String, Object?> frame, {
    Map<String, Object?>? transfer,
  }) async {
    if (active) return true;
    _owner?.stop();
    _owner = this;
    final id = _session = _id();
    _channel.setMethodCallHandler(_handle);
    String? result;
    try {
      result = await _channel
          .invokeMethod<String>('start', {
            'id': id,
            'frame': frame,
            'transfer': ?transfer,
          })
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

  Future<void> update(
    Map<String, Object?>? frame, {
    Map<String, Object?>? transfer,
    Map<String, Object?>? auto,
    Map<String, Object?>? fuel,
    Map<String, Object>? coordination,
    Map<String, Object>? rescue,
    String? groupFeedback,
  }) async {
    final id = _session;
    if (!active || id == null) return;
    try {
      final accepted = await _channel.invokeMethod<bool>('update', {
        'id': id,
        'frame': ?frame,
        'auto': ?auto,
        'fuel': ?fuel,
        'coordination': ?coordination,
        'rescue': ?rescue,
        'groupFeedback': ?groupFeedback,
        'transfer': ?transfer,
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
    if (call.method == 'autoOn' || call.method == 'autoOff') {
      _projecting = call.method == 'autoOn';
    }
    if (call.method == 'autoStop') _stoppedByAuto = true;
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
    active = shared = _projecting = _stoppedByAuto = false;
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
