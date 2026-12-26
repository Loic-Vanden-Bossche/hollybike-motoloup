import 'dart:math' as math;

import 'guide_route.dart';

/// Personal range from assets/ride_map/fuel_assistant.js, equivalent to
/// FuelAssistant.range(preferences, scope, at, null, now). The reading is an
/// absolute limit along the original stage, in metres. Times are epoch ms.
class GuideFuel {
  final double _time, _limit, _capacity, _reserve;

  const GuideFuel._(this._time, this._limit, this._capacity, this._reserve);

  /// Same local key as FuelAssistant.scope. Only longitude and latitude
  /// participate, in track order. Distances and signed URLs can change.
  static String scope(GuideRoute route, int? stepId) {
    if (stepId != null && stepId != 0) return 'step:$stepId';
    if (route.path.length < 2) return 'nearby';
    var hash = 2166136261;
    void mix(double coordinate) {
      // JS Math.round breaks ties towards +infinity, including west of 0°.
      final scaled = coordinate * 1e5;
      final lower = scaled.floor();
      hash ^= scaled >= lower + .5 ? lower + 1 : lower;
      // Math.imul(hash, 16777619) modulo 2^32, also exact on Dart web.
      hash = ((hash << 24) + hash * 403) & 0xffffffff;
    }

    for (final point in route.path) {
      mix(point.x);
      mix(point.y);
    }
    return 'track:$hash';
  }

  static GuideFuel? read(
    Map<String, dynamic> preferences,
    String scope,
    int now,
  ) {
    final bike = preferences['bike'], reading = preferences['reading'];
    if (bike is! Map || reading is! Map || reading['key'] != scope) {
      return null;
    }
    double? finite(Object? value) =>
        value is num && value.isFinite ? value.toDouble() : null;
    final time = finite(reading['time']), limit = finite(reading['limit']);
    final tank = finite(bike['tank']), reserve = finite(bike['reserve']);
    final consumption = finite(preferences['consumption']);
    if (time == null ||
        limit == null ||
        tank == null ||
        tank <= 0 ||
        reserve == null ||
        reserve < 0 ||
        consumption == null ||
        consumption <= 0) {
      return null;
    }

    // The assistant rounds down to whole km before applying the reserve.
    final capacity = (100 * tank / consumption).floorToDouble() * 1000;
    final reserveMeters = reserve * 1000;
    if (!capacity.isFinite || capacity <= reserveMeters) return null;
    final fuel = GuideFuel._(time, limit, capacity, reserveMeters);
    return fuel.valid(now) ? fuel : null;
  }

  bool newerThan(GuideFuel other) => _time > other._time;

  bool valid(int now) {
    final age = now - _time;
    return age >= -3000 && age <= Duration.millisecondsPerDay;
  }

  double remaining(double at) =>
      at.isFinite ? (_limit - at).clamp(0.0, _capacity) : 0;

  double usable(double at) => math.max(0.0, remaining(at) - _reserve);
}
