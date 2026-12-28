import 'package:hollybike/event/trip/trip.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/shared/types/position.dart';

import '../services/route_weather.dart';
import '../services/weather_forecast_api.dart';
import 'weather_forecast_grouped.dart';

typedef WeatherPlace = ({String label, Position position});

/// Point forecasts use only locations already on the outing. Sampling a GPX
/// and calculating passage times remain explicit actions on the route screen.
class WeatherTrip {
  final EventDetails details;
  final DateTime now;
  WeatherTrip(this.details, {DateTime? clock})
    : now = (clock ?? DateTime.now()).toLocal();

  late final start = details.event.startDate.toLocal();
  late final end = details.event.endDate?.toLocal();
  late final reference = start.isAfter(now) ? start : now;

  /// A refresh may remove the original hour while this screen is still open.
  DateTime referenceFor(DateTime? updatedAt) =>
      updatedAt != null && updatedAt.isAfter(reference) ? updatedAt : reference;

  late final availableFrom = DateTime(
    start.year,
    start.month,
    start.day - WeatherForecastApi.daysAhead,
  );
  late final early = now.isBefore(availableFrom);
  late final hasTrack = RouteWeather.available(details);
  late final hasStage = RouteWeather.stages(details)
      .any((ride) => ride.file?.trim().isNotEmpty == true);

  late final check =
      hasTrack &&
      !multiDay(details.event) &&
      start.isAfter(now.subtract(const Duration(minutes: 15)));
  late final route =
      (hasTrack || dayCount(details.event) > 1 && hasStage) &&
      !early &&
      start.isAfter(now.subtract(const Duration(days: 6))) &&
      (end ?? start)
          .add(const Duration(hours: 3))
          .isBefore(now.add(const Duration(days: 15)));

  late final visible =
      details.event.status != EventStatusState.finished &&
      details.event.status != EventStatusState.canceled &&
      (end == null || !end!.isBefore(now)) &&
      (places.isNotEmpty || check || route || early && hasTrack);

  late final List<WeatherPlace> places = _places();

  List<WeatherPlace> _places() {
    final steps = RouteWeather.stages(details);
    final places = <WeatherPlace>[];
    final seen = <(String, String)>{};
    void add(Position? pos, String label) {
      if (pos == null ||
          !(pos.latitude.abs() <= 90 && pos.longitude.abs() <= 180)) {
        return;
      }
      if (seen.add((
        pos.latitude.toStringAsFixed(3),
        pos.longitude.toStringAsFixed(3),
      ))) {
        places.add((label: label, position: pos));
      }
    }

    for (final (i, step) in steps.indexed) {
      final stage = 'Étape ${i + 1}';
      add(step.start, i == 0 ? 'Départ' : stage);
      add(step.destination, steps.length == 1 ? 'Destination' : stage);
      add(step.end, i == steps.length - 1 ? 'Arrivée' : 'Fin ${i + 1}');
    }
    // A selected stage can have richer metadata than the overview.
    add(details.currentJourney?.destination, 'Destination');
    return places;
  }
}

String weatherPlaceName(Position pos) {
  for (final name in [
    pos.cityName,
    pos.placeName,
    pos.countyName,
    pos.stateName,
    pos.countryName,
  ]) {
    if (name != null && name.trim().isNotEmpty) return name.trim();
  }
  return '${pos.latitude.toStringAsFixed(3)}°, ${pos.longitude.toStringAsFixed(3)}°';
}

/// Compare absolute instants, including the repeated hour at the end of DST.
HourlyWeather? weatherAt(Iterable<HourlyWeather> hours, DateTime when) {
  for (final hour in hours) {
    final elapsed = when.difference(hour.rawTime);
    if (!elapsed.isNegative && elapsed < const Duration(hours: 1)) return hour;
  }
  return null;
}
