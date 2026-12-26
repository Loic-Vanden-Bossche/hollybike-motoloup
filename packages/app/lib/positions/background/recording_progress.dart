import 'package:geolocator/geolocator.dart';

import 'ride_points.dart';

/// Incremental projection of flushed points. The thumbnail travels on the
/// in-process engine channel only. Never include it in a tap, push or log.
class RecordingProgress {
  int _read = 0, _activeMs = 0, _gain = 0;
  double _meters = 0;
  double? _height;
  int? _previewAt;
  bool _hasGain = false;
  final _segments = <int>[];

  static bool _valid(List<int> p) =>
      p.length >= 6 &&
      p[4] >= 0 &&
      p[4] <= 500 &&
      p[1].abs() <= 18000000 &&
      p[2].abs() <= 8500000;

  // Zero also encodes missing altitude in older journals.
  static double? _alt(List<int> p) =>
      p[3] != 0 && p[3] >= -10000 && p[3] <= 120000 ? p[3] / 10 : null;

  Map<String, Object>? take(
    List<List<int>> fixes, {
    int? personalMeters,
    bool? connected,
    Set<int> breaks = const {},
  }) {
    if (fixes.length <= _read) return null;
    for (var i = _read; i < fixes.length; i++) {
      final b = fixes[i];
      final a = i == 0 ? null : fixes[i - 1];
      final elapsed = a == null || a.isEmpty || b.isEmpty ? 0 : b[0] - a[0];
      final joined = elapsed > 0 && elapsed <= 120000 && !breaks.contains(i);
      if (joined) _activeMs += elapsed;
      final valid = _valid(b);
      final alt = valid ? _alt(b) : null;
      final distance = a != null && joined && valid && _valid(a)
          ? Geolocator.distanceBetween(
              a[2] / 1e5,
              a[1] / 1e5,
              b[2] / 1e5,
              b[1] / 1e5,
            )
          : double.infinity;
      if (!distance.isFinite || distance >= elapsed * .1) {
        if (valid) _segments.add(i);
        _height = alt;
        continue;
      }
      if (alt == null) _height = null;
      if (distance <= 2 || b[5] >= 0 && b[5] <= 45) continue;
      _meters += distance;
      if (alt != null) {
        final delta = alt - (_height ??= alt);
        _hasGain = true;
        if (delta.abs() >= 5) {
          if (delta > 0) _gain += delta.round();
          _height = alt;
        }
      }
    }
    _read = fixes.length;
    final last = fixes.last;
    if (last.length < 6) return null;
    final valid = _valid(last);
    final meters = personalMeters?.toDouble() ?? _meters;
    final draw =
        _read > 1 && (_previewAt == null || last[0] - _previewAt! >= 15000);
    if (draw) _previewAt = last[0];
    return {
      'version': 1,
      'distance': meters / 1000,
      'durationMs': _activeMs,
      if (_activeMs > 0) 'averageKmh': meters * 3600 / _activeMs,
      if (valid && _alt(last) != null) 'altitudeMeters': _alt(last)!,
      if (_hasGain) 'ascentMeters': _gain,
      if (draw) 'preview': _preview(fixes),
      if (last[5] >= 0 && last[5] <= 15000 && valid)
        'speed': last[5] * 36 / 1000,
      'savedAt': last[0],
      'approximate': !valid,
      'canFinish': _read >= 2,
      'connected': ?connected,
    };
  }

  /// Bound both CPU work and IPC. Preserve discontinuities even when a bad
  /// point was skipped by the sampler. Empty rows lift the pen.
  List<List<num?>> _preview(List<List<int>> fixes) {
    final path = <List<num?>>[];
    final last = fixes.length - 1;
    final count = last.clamp(1, 63);
    var segment = 0, previous = -1;
    for (var n = 0; n <= count; n++) {
      final i = (last * n / count).round();
      final p = fixes[i];
      if (!_valid(p)) continue;
      while (segment + 1 < _segments.length && _segments[segment + 1] <= i) {
        segment++;
      }
      if (previous >= 0 && _segments[segment] > previous) path.add([]);
      path.add([p[1] / 1e5, p[2] / 1e5, _alt(p)]);
      previous = i;
    }
    return ridePoints(path);
  }
}
