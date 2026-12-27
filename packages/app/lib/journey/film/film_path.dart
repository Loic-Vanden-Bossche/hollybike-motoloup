import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import '../utils/replay_track.dart';

typedef Sample = ({Offset xy, double at});
typedef _Lead = ({Offset xy, Offset direction});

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
  // Keep the detailed street geometry at either end of a long stage.
  final edge = !recording && points.length > 1192 ? 96 : 0;
  final n = math.min(points.length, 1000 + edge * 2);
  return List.generate(n, (i) {
    final index = i < edge
        ? i
        : i >= n - edge
        ? points.length - n + i
        : edge +
              ((i - edge) * (points.length - 2 * edge - 1) / (n - 2 * edge - 1))
                  .round();
    final p = points[index];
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
  final _clocks = <int, List<double?>>{};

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

  _Lead _lead(int index, double at) {
    final l = legs[index];
    final i = segment(l, at);
    return (xy: between(l[i - 1], l[i], at), direction: l[i].xy - l[i - 1].xy);
  }

  Offset focus(double fraction) {
    if (legs.isEmpty) return Offset.zero;
    final (index, at) = cursor(fraction);
    return local(_lead(index, at).xy);
  }

  Offset cameraFocus(double fraction) => cameraPose(fraction, null).center;

  /// Follow the valley on both sides of the cursor. The filter is symmetric
  /// in distance, so playback, a seek and the encoder see the same scenery.
  ({Offset center, double height, double follow}) cameraPose(
    double fraction,
    double Function(Offset)? elevation, {
    bool street = false,
  }) {
    if (legs.isEmpty) return (center: Offset.zero, height: 0, follow: 0);
    final (index, at) = cursor(fraction);
    final line = legs[index];
    final end = line.last.at;
    final radius = math.min(end * .066, street ? 85.0 : meters * .095);
    final lead = local(_lead(index, at).xy);
    if (radius <= 0) return (center: lead, height: 0, follow: 0);
    var center = Offset.zero;
    var altitude = 0.0;
    var sum = 0.0;
    for (var j = -20; j <= 20; j++) {
      final distance = (at + j * radius / 20).clamp(0.0, end);
      final point = local(_lead(index, distance).xy);
      final weight = 1 + math.cos(j * math.pi / 20);
      center += point * weight;
      altitude += (elevation?.call(point) ?? 0) * weight;
      sum += weight;
    }
    final offset = center / sum - lead;
    final blend = math.min(
      1.0,
      math.min(
        math.min(at, end - at) * 2 / radius,
        .052 / math.max(offset.distance, 1e-8),
      ),
    );
    // Pull out over disconnected stage changes instead of flying across
    // fictitious kilometres or jumping from one end of the map to the other.
    double frame(double distance, Offset a, Offset b) {
      if ((a - b).distance <= span * .005) return 1;
      final f = (distance / radius).clamp(0.0, 1.0);
      return f * f * (3 - 2 * f);
    }

    var follow = 1.0;
    if (index > 0) follow = frame(at, legs[index - 1].last.xy, line.first.xy);
    if (index + 1 < legs.length) {
      follow *= frame(end - at, line.last.xy, legs[index + 1].first.xy);
    }
    return (
      center: lead + offset * blend,
      height: altitude / sum,
      follow: follow,
    );
  }

  // Match a stage once, in route order, independently of playback and seeks.
  // Keep at least the interactive replay's 120 intervals. On long stages
  // use the track's resolution to avoid hiding riders long before a GPS gap.
  List<double?> _stageClock(int index) {
    if (riders.length < 2) return [];
    final end = legs[index].last.at;
    final steps = math.max(120, legs[index].length - 1);
    final leads = List.generate(
      steps + 1,
      (i) => _lead(index, end * (i / steps)),
    );
    final matches = <List<double?>>[];
    for (final line in riders) {
      final times = <double?>[];
      var from = double.negativeInfinity;
      for (final lead in leads) {
        final stamp = _alongRoute(line, lead, from: from)?.at;
        if (stamp != null) from = stamp;
        times.add(stamp);
      }
      matches.add(times);
    }
    // Use one forward recording covering at least a tenth of the stage,
    // and only if a second rider was there at the same time.
    var best = (steps / 10).ceil() - 1;
    var clock = <double?>[];
    for (final times in matches) {
      final count = times.nonNulls.length;
      if (count <= best) continue;
      if (matches.any((other) => other != times && _concurrent(times, other))) {
        best = count;
        clock = times;
      }
    }
    return clock;
  }

  // Two recordings may overlap only during a GPS outage. Compare their
  // actual, ordered intervals, not just the first and last timestamps.
  bool _concurrent(List<double?> a, List<double?> b) {
    var i = 1, j = 1;
    while (i < a.length && j < b.length) {
      final start = a[i - 1], end = a[i];
      final other = b[j - 1], until = b[j];
      if (start == null ||
          end == null ||
          end <= start ||
          end - start > filmGpsGapMs) {
        i++;
      } else if (other == null ||
          until == null ||
          until <= other ||
          until - other > filmGpsGapMs) {
        j++;
      } else if (end <= other) {
        i++;
      } else if (until <= start) {
        j++;
      } else {
        return true;
      }
    }
    return false;
  }

  Offset? riderAt(List<Sample> line, double fraction) {
    if (legs.isEmpty) return _atTime(line, first + (last - first) * fraction);
    final (index, at) = cursor(fraction);
    final clock = _clocks.putIfAbsent(index, () => _stageClock(index));
    if (clock.isEmpty) {
      // Separate rides have no common time. Keep their lateral offsets.
      final crossing = _alongRoute(line, _lead(index, at));
      return crossing == null ? null : local(crossing.xy);
    }
    final step =
        (at / legs[index].last.at).clamp(0.0, 1.0) * (clock.length - 1);
    final i = step.floor();
    final j = step.ceil();
    final a = clock[i], b = clock[j];
    if (a == null || b == null || b - a > filmGpsGapMs) return null;
    return _atTime(line, a + (b - a) * (step - i));
  }

  Offset? _atTime(List<Sample> line, double t) {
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
  /// recording. Only consider forward crossings so a return leg cannot
  /// move a rider backwards along the outbound track.
  Sample? _alongRoute(
    List<Sample> line,
    _Lead lead, {
    double from = double.negativeInfinity,
  }) {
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
    Sample? nearest;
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
        final stamp = a.at + t * (b.at - a.at);
        if (stamp < from) continue;
        final xy = a.xy + delta * t;
        final distance = (xy - lead.xy).distanceSquared;
        if (distance < best) {
          nearest = (xy: xy, at: stamp);
          best = distance;
        }
      }
    }
    return nearest;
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
