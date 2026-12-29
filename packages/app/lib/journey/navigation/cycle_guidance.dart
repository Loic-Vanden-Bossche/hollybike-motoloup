import 'dart:math' as math;

/// Conservative estimates for untimed traces. A rider's chosen speed takes
/// precedence, and recorded roadbook timings take precedence over both.
double cycleSpeed(String activity, Object? speed) {
  if (activity == 'moto') return 50;
  if (speed is num && speed.isFinite && speed >= 3 && speed <= 60) {
    return speed.toDouble();
  }
  return switch (activity) {
    'road' => 23,
    'hybrid' => 17,
    'gravel' => 16,
    'mtb' => 11,
    _ => 14,
  };
}

/// Replay metrics are sampled at uniform distances. Report the top of the
/// current climb, not the highest summit of the entire day.
class CycleElevation {
  final List<double> samples;
  const CycleElevation(this.samples);

  static CycleElevation? read(Object? values) {
    if (values is! List || values.length < 2 || values.length > 1024) {
      return null;
    }
    final heights = <double>[];
    for (final height in values) {
      if (height is! num || !height.isFinite || height.abs() > 10000) {
        return null;
      }
      heights.add(height.toDouble());
    }
    return CycleElevation(heights);
  }

  ({double grade, int? climb, int? distance}) at(double meters, double total) {
    final spacing = total / (samples.length - 1);
    final index = (meters / spacing).floor().clamp(0, samples.length - 2);
    final ahead = math.min(samples.length - 1, index + (60 / spacing).ceil());
    final grade =
        (samples[ahead] - samples[index]) * 100 / ((ahead - index) * spacing);
    var top = index;
    for (var i = index + 1; i < samples.length; i++) {
      if (samples[i] > samples[top]) top = i;
      if (samples[top] - samples[i] > 4 || (i - top) * spacing > 200) break;
    }
    final gain = (samples[top] - samples[index]).round();
    final climbing = grade > 0 && gain >= 5;
    return (
      grade: grade,
      climb: climbing ? gain : null,
      distance: climbing ? (top * spacing - meters).round() : null,
    );
  }
}
