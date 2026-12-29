import 'package:hollybike/solo/solo_plan.dart';

/// The type of way and its surface are separate observations. A road may
/// have a known category and no surface tag, or vice versa.
Map<String, int> surfaceCoverage(
  List<Point> path,
  List<Map<String, dynamic>> terrain,
) {
  final measured = List<bool>.filled(path.length, false);
  for (final section in terrain) {
    final from = section['from'],
        to = section['to'],
        value = section['surface'];
    if (from is! int ||
        to is! int ||
        from < 0 ||
        from >= to ||
        to >= path.length ||
        value is! String ||
        value.trim().isEmpty ||
        value == 'unknown') {
      continue;
    }
    measured.fillRange(from + 1, to + 1, true);
  }
  var total = 0.0, known = 0.0;
  for (var i = 1; i < path.length; i++) {
    final length = metersBetween(path[i - 1], path[i]);
    total += length;
    if (measured[i]) known += length;
  }
  if (total == 0) return const {};
  // Never claim complete coverage for a partly undocumented route.
  return {
    'surfacePercent': known >= total
        ? 100
        : (known * 100 / total).round().clamp(0, 99),
    'surfaceUnknown': (total - known).round(),
  };
}
