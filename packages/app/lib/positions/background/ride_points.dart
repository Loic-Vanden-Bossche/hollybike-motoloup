import 'dart:math' as math;

/// The notification gets a schematic shape, never the geographic origin.
/// Preserve gaps and unwrap the shortest longitude delta at the dateline.
List<List<num?>> ridePoints(Iterable<List<num?>> samples) {
  final points = <List<num?>>[];
  double? x, y;
  double east = 0, north = 0;
  for (final sample in samples.take(128)) {
    if (sample.length < 2) {
      points.add([]);
      continue;
    }
    final lon = sample[0]!.toDouble(), lat = sample[1]!.toDouble();
    if (x != null && y != null) {
      final delta = (lon - x + 540) % 360 - 180;
      east += delta * math.cos((lat + y) * math.pi / 360) * 111195;
      north += (lat - y) * 111195;
    }
    x = lon;
    y = lat;
    points.add([east.round(), north.round(), sample.elementAtOrNull(2)]);
  }
  return points;
}
