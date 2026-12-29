import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import 'solo_plan.dart';

/// The exact, local preview of the LineStrings that will become club stages.
/// Only GPS coordinates are copied. The recording and its pauses stay intact.
class ClubCopy {
  static const radii = [0, 50, 100, 250, 500, 1000, 2000];

  final int startRadius, endRadius;
  final List<List<Point>> lines;
  final double meters;
  final bool reentered;
  final List<String> noteIds;
  ClubCopy withNotes(Iterable<String> ids) => ClubCopy._(
    startRadius,
    endRadius,
    lines,
    meters,
    reentered,
    List.unmodifiable(ids.toSet()),
  );

  ClubCopy._(
    this.startRadius,
    this.endRadius,
    this.lines,
    this.meters,
    this.reentered, [
    this.noteIds = const [],
  ]);

  factory ClubCopy(
    List<Point> trace,
    List<int> breaks, {
    required int startRadius,
    required int endRadius,
  }) {
    if (!radii.contains(startRadius) || !radii.contains(endRadius)) {
      throw const FormatException('Rayon de protection invalide.');
    }
    final result = <List<Point>>[];
    var meters = 0.0;
    var reentered = false;
    final start = startRadius > 0 && trace.isNotEmpty
        ? _Zone(trace.first, startRadius)
        : null;
    final end = endRadius > 0 && trace.isNotEmpty
        ? _Zone(trace.last, endRadius)
        : null;
    var leftStart = false, passedEnd = false;
    for (final section in sections(trace, breaks)) {
      var first = 0;
      var distance = 0.0;
      void finish(int last) {
        if (distance == 0) return;
        result.add(
          List<Point>.unmodifiable(
            section
                .getRange(first, last)
                .map((p) => List<double>.unmodifiable([p[0], p[1]])),
          ),
        );
        meters += distance;
        distance = 0;
      }

      for (var i = 1; i < section.length; i++) {
        final a = section[i - 1], b = section[i];
        final nearStart = start?.intersects(a, b) ?? false;
        final nearEnd = end?.intersects(a, b) ?? false;
        // A loop may finish inside the start zone, or begin in the end
        // zone. Track the two visits independently even if the zones overlap.
        // Even a single fix outside between two visits counts as a return.
        if (nearStart && (leftStart || !start!.contains(a)) ||
            nearEnd && !end!.contains(b) ||
            !nearEnd && passedEnd) {
          reentered = true;
        }
        if (!nearStart) leftStart = true;
        if (nearEnd) passedEnd = true;
        // Never join points across a masked stretch, even if a single
        // sparse GPS segment crosses the zone with both ends outside it.
        if (nearStart || nearEnd) {
          finish(i);
          first = i;
        } else {
          distance += metersBetween(a, b);
        }
      }
      finish(section.length);
    }
    return ClubCopy._(
      startRadius,
      endRadius,
      List.unmodifiable(result),
      meters,
      reentered,
    );
  }

  // Bind the resumable upload to the geometry that was actually reviewed.
  // Never write a second set of GPS coordinates into the transfer journal.
  late final String fingerprint = sha256
      .convert(utf8.encode(jsonEncode([startRadius, endRadius, lines])))
      .toString();

  Map<String, dynamic> get protection => {
    'start': startRadius,
    'end': endRadius,
    'fingerprint': fingerprint,
    if (noteIds.isNotEmpty) 'notes': noteIds,
  };

  factory ClubCopy.restore(
    List<Point> trace,
    List<int> breaks,
    Object? protection,
  ) {
    if (protection case {
      'start': int start,
      'end': int end,
      'fingerprint': String expected,
    }) {
      final copy = ClubCopy(trace, breaks, startRadius: start, endRadius: end);
      if (copy.fingerprint == expected) {
        final saved = (protection as Map)['notes'];
        return saved is List ? copy.withNotes(saved.cast<String>()) : copy;
      }
    }
    throw const FormatException(
      'Le tracé ne correspond plus à la copie vérifiée. Envoi interrompu.',
    );
  }
}

class _Zone {
  static const _meters = 6371000 * math.pi / 180;
  final Point center;
  final int radius;
  // Use the narrowest longitude scale in the zone to err on the private side.
  late final double _longitude =
      _meters * math.cos((center[1].abs() + radius / _meters) * math.pi / 180);

  _Zone(this.center, this.radius);

  static double _wrap(double delta) => (delta + 180) % 360 - 180;

  bool contains(Point p) => intersects(p, p);

  bool intersects(Point a, Point b) {
    final y = (a[1] - center[1]) * _meters;
    final dy = (b[1] - a[1]) * _meters;
    if (y.abs() > radius && y.abs() - dy.abs() > radius) return false;
    final x = _wrap(a[0] - center[0]) * _longitude;
    final dx = _wrap(b[0] - a[0]) * _longitude;
    final squared = dx * dx + dy * dy;
    final t = squared == 0 ? 0.0 : (-(x * dx + y * dy) / squared).clamp(0, 1);
    final px = x + t * dx, py = y + t * dy;
    return px * px + py * py <= radius * radius;
  }
}
