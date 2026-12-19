import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import '../utils/replay_track.dart';

typedef Sample = ({Offset xy, double at});

/// Coordinates in Web Mercator world units. Distances use the original GPS
/// polyline, even when the displayed geometry has been simplified.
Offset world(num lon, num lat) {
  final angle = lat * math.pi / 180;
  return Offset(
    (lon + 180) / 360,
    (1 - math.log(math.tan(math.pi / 4 + angle / 2)) / math.pi) / 2,
  );
}

List<Sample> filmLine((String, bool) input) {
  final (raw, recording) = input;
  final List points = recording
      ? prepareCompanion(raw)
      : jsonDecode(prepareReplay(raw))['points'];
  if (points.length < 2) return [];
  final n = math.min(points.length, 1000);
  return List.generate(n, (i) {
    final p = points[(i * (points.length - 1) / (n - 1)).round()];
    return (xy: world(p[0], p[1]), at: (p[2] as num).toDouble());
  });
}

int segment(List<Sample> line, double at) {
  var lo = 1;
  var hi = line.length - 1;
  while (lo < hi) {
    final mid = (lo + hi) ~/ 2;
    if (line[mid].at < at) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  return lo;
}

Offset between(Sample a, Sample b, double at) => Offset.lerp(
  a.xy,
  b.xy,
  b.at == a.at ? 1 : ((at - a.at) / (b.at - a.at)).clamp(0, 1),
)!;

class FilmPath {
  final List<List<Sample>> legs;
  final List<List<Sample>> riders;
  late final double length = legs.fold<double>(0, (v, l) => v + l.last.at);
  late final double first = riders.map((l) => l.first.at).reduce(math.min);
  late final double last = riders.map((l) => l.last.at).reduce(math.max);
  late final Offset center;
  late final double span;
  late final double meters;

  FilmPath(this.legs, this.riders) {
    final lines = legs.isEmpty ? riders : legs;
    if (lines.isEmpty) return;
    var bounds = Rect.fromPoints(lines.first.first.xy, lines.first.first.xy);
    for (final l in lines) {
      for (final p in l) {
        bounds = bounds.expandToInclude(Rect.fromPoints(p.xy, p.xy));
      }
    }
    center = bounds.center;
    span = math.max(.00005, math.max(bounds.width, bounds.height));
    final lat =
        math.atan(math.exp((.5 - center.dy) * 2 * math.pi)) * 2 - math.pi / 2;
    meters = math.cos(lat) * 40075017 * span;
  }

  bool get empty => legs.isEmpty && riders.isEmpty;
  Offset local(Offset p) => (p - center) / span;

  /// Do not connect separate stages with fictional kilometres.
  (int, double) cursor(double fraction) {
    var at = fraction * length;
    for (var i = 0; i < legs.length; i++) {
      if (at <= legs[i].last.at) return (i, at);
      at -= legs[i].last.at;
    }
    return (legs.length - 1, legs.last.last.at);
  }

  Offset focus(double fraction) {
    if (legs.isEmpty) return Offset.zero;
    final (index, at) = cursor(fraction);
    final l = legs[index];
    final i = segment(l, at);
    return local(between(l[i - 1], l[i], at));
  }

  /// Tracks share one clock. Never show a rider before starting, after
  /// finishing, or interpolate across a break in GPS reception.
  Offset? riderAt(List<Sample> line, double fraction) {
    final t = first + (last - first) * fraction;
    if (t < line.first.at || t > line.last.at) return null;
    final i = segment(line, t);
    if (line[i].at - line[i - 1].at > 180000 &&
        t != line[i].at &&
        t != line[i - 1].at) {
      return null;
    }
    return local(between(line[i - 1], line[i], t));
  }

  double? photoAt(Offset xy) {
    double? result;
    var best = 350.0;
    var start = 0.0;
    for (final leg in legs) {
      for (var i = 1; i < leg.length; i++) {
        final a = leg[i - 1];
        final b = leg[i];
        final d = b.xy - a.xy;
        if (d.distanceSquared == 0) continue;
        final v = xy - a.xy;
        final t = ((v.dx * d.dx + v.dy * d.dy) / d.distanceSquared).clamp(
          0.0,
          1.0,
        );
        final distance = (v - d * t).distance * meters / span;
        if (distance <= best) {
          best = distance;
          result = (start + a.at + t * (b.at - a.at)) / length;
        }
      }
      start += leg.last.at;
    }
    return result;
  }
}
