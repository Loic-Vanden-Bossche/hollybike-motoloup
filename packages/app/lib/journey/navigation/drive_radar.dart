import 'dart:async';

import 'package:hollybike/weather/services/radar_service.dart';

typedef RadarObservation = ({int time, String path});

/// A single, static observation for the two riding dashboards. Only the
/// manifest is read here. Neither the rider's fixes nor the route are inputs.
class DriveRadar {
  DriveRadar(this._publish, {Future<RadarObservation?> Function()? load})
    : _load = load ?? _latest;

  final void Function(Map<String, Object>? value) _publish;
  final Future<RadarObservation?> Function() _load;
  Timer? _timer;
  bool _active = false;
  int _revision = 0;

  static Future<RadarObservation?> _latest() async {
    final timeline = await RadarService().load();
    if (timeline.stale) return null;
    final time = timeline.latest;
    return (time: time, path: timeline.pathFor(time));
  }

  /// Active only while opted in, visible and attached to a live map.
  set active(bool value) {
    if (value == _active) return;
    _active = value;
    _revision++;
    _timer?.cancel();
    if (!value) {
      _publish(null);
      return;
    }
    _publish(const {'loading': true});
    unawaited(_refresh(_revision));
  }

  Future<void> _refresh(int revision) async {
    RadarObservation? latest;
    try {
      latest = await _load();
    } catch (_) {
      // Unavailable imagery must not be interpreted as a dry road.
    }
    if (revision != _revision) return;
    _publish(
      latest == null
          ? const {'failed': true}
          : {'time': latest.time, 'path': latest.path},
    );
    _timer = Timer(const Duration(minutes: 5), () => _refresh(revision));
  }

  void dispose() {
    _timer?.cancel();
    _revision++;
  }
}
