import 'package:geolocator/geolocator.dart';

/// Project only points actually flushed to the journal. Both types of
/// recording use the same units. Coordinates never leave this projection.
class RecordingProgress {
  int _read = 0;
  double _meters = 0;

  Map<String, Object>? take(
    List<List<int>> fixes, {
    int? personalMeters,
    bool? connected,
  }) {
    if (fixes.length <= _read) return null;
    if (personalMeters != null) {
      // The solo log already accounts for explicit pauses and GPS jumps.
      _meters = personalMeters.toDouble();
    } else {
      // Once on resume, then one segment per new point. Do not connect
      // separate runs, count jitter at rest or extrapolate through GPS loss.
      for (var i = _read == 0 ? 1 : _read; i < fixes.length; i++) {
        final a = fixes[i - 1], b = fixes[i];
        if (a.length < 6 || b.length < 6) continue;
        final elapsed = b[0] - a[0];
        if (elapsed <= 0 ||
            elapsed > 120000 ||
            a[4] > 500 ||
            b[4] > 500 ||
            (b[5] >= 0 && b[5] <= 45)) {
          continue;
        }
        final distance = Geolocator.distanceBetween(
          a[2] / 1e5,
          a[1] / 1e5,
          b[2] / 1e5,
          b[1] / 1e5,
        );
        if (distance > 2 && distance < elapsed * .1) _meters += distance;
      }
    }
    _read = fixes.length;
    final last = fixes.last;
    if (last.length < 6) return null;
    return {
      'distance': _meters / 1000,
      if (last[5] >= 0 && last[5] <= 15000 && last[4] <= 500)
        'speed': last[5] * 36 / 1000,
      'savedAt': last[0],
      'approximate': last[4] > 500,
      'canFinish': _read >= 2,
      'connected': ?connected,
    };
  }
}
