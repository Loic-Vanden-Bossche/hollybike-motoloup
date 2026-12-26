import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import '../utils/replay_track.dart';

typedef Sample = ({Offset xy, double at});

const filmGpsGapMs = 180000;
const _blockSize = 16;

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
  final _riderBounds = Map<List<Sample>, List<Rect>>.identity();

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

  ({Offset xy, Offset direction}) _lead(double fraction) {
    final (index, at) = cursor(fraction);
    final l = legs[index];
    final i = segment(l, at);
    return (xy: between(l[i - 1], l[i], at), direction: l[i].xy - l[i - 1].xy);
  }

  Offset focus(double fraction) =>
      legs.isEmpty ? Offset.zero : local(_lead(fraction).xy);

  /// Smooth the camera without averaging locations on disconnected stages.
  Offset cameraFocus(double fraction) {
    if (legs.isEmpty) return Offset.zero;
    final (index, at) = cursor(fraction);
    final line = legs[index];
    final step = line.last.at * .009;
    var center = Offset.zero;
    for (var j = -5; j <= 5; j++) {
      final distance = (at + j * step).clamp(0.0, line.last.at);
      final i = segment(line, distance);
      center += local(between(line[i - 1], line[i], distance));
    }
    return center / 11;
  }

  /// With no planned route, the recordings' shared clock is the only cursor.
  Offset? riderAt(List<Sample> line, double fraction) {
    if (legs.isNotEmpty) return _alongRoute(line, fraction);
    final t = first + (last - first) * fraction;
    if (t < line.first.at || t > line.last.at) return null;
    final i = segment(line, t);
    if (line[i].at - line[i - 1].at > filmGpsGapMs &&
        t != line[i].at &&
        t != line[i - 1].at) {
      return null;
    }
    return local(between(line[i - 1], line[i], t));
  }

  /// Intersect the line perpendicular to the lead with each nearby GPS
  /// recording. A rider advances at the exact same distance along the route,
  /// retaining the recorded lateral offset. Only consider forward crossings
  /// so a return leg cannot move a rider backwards along the outbound track.
  Offset? _alongRoute(List<Sample> line, double fraction) {
    final lead = _lead(fraction);
    final radius = 250 * span / meters;
    // Cull blocks of consecutive segments before doing per-frame projections.
    final blocks = _riderBounds.putIfAbsent(line, () {
      final result = <Rect>[];
      for (var i = 0; i < line.length - 1; i += _blockSize) {
        var box = Rect.fromPoints(line[i].xy, line[i].xy);
        final end = math.min(i + _blockSize, line.length - 1);
        for (var j = i + 1; j <= end; j++) {
          box = box.expandToInclude(Rect.fromPoints(line[j].xy, line[j].xy));
        }
        result.add(box.inflate(radius));
      }
      return result;
    });
    final d = lead.direction;
    Offset? nearest;
    var best = radius * radius;
    for (final (block, box) in blocks.indexed) {
      if (!box.contains(lead.xy)) continue;
      final end = math.min((block + 1) * _blockSize, line.length - 1);
      for (var i = block * _blockSize; i < end; i++) {
        final a = line[i], b = line[i + 1];
        final delta = b.xy - a.xy;
        final forward = delta.dx * d.dx + delta.dy * d.dy;
        if (forward <= 0) continue;
        final v = lead.xy - a.xy;
        final t = (v.dx * d.dx + v.dy * d.dy) / forward;
        if (t < 0 || t > 1) continue;
        if (b.at - a.at > filmGpsGapMs && t > 0 && t < 1) continue;
        final xy = a.xy + delta * t;
        final distance = (xy - lead.xy).distanceSquared;
        if (distance < best) {
          nearest = xy;
          best = distance;
        }
      }
    }
    return nearest == null ? null : local(nearest);
  }

  double? photoAt(Offset xy) => photoPin(xy)?.progress;

  /// Anchor the bubble and pause the film at the same point on the line.
  ({double progress, Offset local})? photoPin(Offset xy) {
    if (empty) return null;
    ({double progress, Offset local})? result;
    final radius = 350 * span / meters;
    var best = radius * radius;
    var start = 0.0;
    final recorded = legs.isEmpty;
    for (final leg in recorded ? riders : legs) {
      for (var i = 1; i < leg.length; i++) {
        final a = leg[i - 1];
        final b = leg[i];
        if (recorded && b.at - a.at > filmGpsGapMs) continue;
        final d = b.xy - a.xy;
        final v = xy - a.xy;
        // A stopped rider can still provide the location of a photo.
        final t = d.distanceSquared == 0
            ? 0.0
            : ((v.dx * d.dx + v.dy * d.dy) / d.distanceSquared).clamp(0.0, 1.0);
        final distance = (v - d * t).distanceSquared;
        if (distance <= best) {
          best = distance;
          final at = a.at + t * (b.at - a.at);
          // cursor() includes the end of the previous leg. Move one millimetre
          // into the new stage for photos taken at its exact starting point.
          final intoLeg = start > 0 && at == 0 ? math.min(.001, b.at) : at;
          result = (
            progress: recorded
                ? (at - first) / (last - first)
                : (start + intoLeg) / length,
            local: local(a.xy + d * t),
          );
        }
      }
      if (!recorded) start += leg.last.at;
    }
    return result;
  }
}
