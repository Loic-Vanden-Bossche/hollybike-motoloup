import 'dart:math' as math;

import 'weather_condition.dart';
import 'weather_forecast_grouped.dart';

String _day(DateTime local) => local.toIso8601String().substring(0, 10);

DateTime? _local(Object? unix) {
  if (unix is! int || unix.abs() > 8640000000000) return null;
  return DateTime.fromMillisecondsSinceEpoch(
    unix * 1000,
    isUtc: true,
  ).toLocal();
}

Map<String, DateTime> _solar(Object? times) => {
  if (times is List)
    for (final time in times.map(_local).whereType<DateTime>())
      _day(time): time,
};

/// Open-Meteo's parallel arrays may have gaps or be shorter than the timeline.
/// Never shift readings into adjacent slots or turn missing rain into 0%.
WeatherForecastGrouped decodeForecast(
  Object? data, {
  required DateTime first,
  required DateTime until,
  required DateTime now,
}) {
  if (data case {'hourly': final Map hours}) {
    final times = hours['time'];
    if (times is! List) throw const FormatException('Horaires manquants.');
    final daily = data['daily'];
    final rise = _solar(daily is Map ? daily['sunrise'] : null);
    final set = _solar(daily is Map ? daily['sunset'] : null);
    final index = <int, int>{
      for (final (i, value) in times.indexed)
        if (value is int) value: i,
    };

    double? read(
      String key,
      int? i, {
      double min = 0,
      double max = double.infinity,
    }) {
      final values = hours[key];
      if (i == null || values is! List || i >= values.length) return null;
      final v = values[i];
      return v is num && v.isFinite && v >= min && v <= max
          ? v.toDouble()
          : null;
    }

    final slots = <String, List<HourlyWeather>>{};
    final extremes = <String, (double, double)>{};
    for (final unix in index.keys.toList()..sort()) {
      final time = _local(unix);
      if (time == null || time.isBefore(first) || !time.isBefore(until)) {
        continue;
      }
      final i = index[unix]!;
      final degrees = read('temperature_2m', i, min: -120, max: 100);
      if (degrees == null) continue;
      final date = _day(time);
      // Daily extremes refer to the full local day, including earlier hours.
      final (low, high) = extremes[date] ?? (degrees, degrees);
      extremes[date] = (math.min(low, degrees), math.max(high, degrees));
      if (!time.add(const Duration(hours: 1)).isAfter(now)) continue;

      final code = read('weather_code', i, max: 99);
      if (code == null || code != code.truncate()) continue;
      final condition = getWeatherCondition(code.toInt());
      if (condition == null) continue;
      final daylight = read('is_day', i, max: 1);
      final sunrise = rise[date], sunset = set[date];
      final day =
          daylight == 1 ||
          (daylight == null &&
              sunrise != null &&
              sunset != null &&
              !time.isBefore(sunrise) &&
              time.isBefore(sunset));
      // Precipitation and peak gusts describe the hour ENDING at the
      // measurement timestamp. Temperatures and mean wind are instantaneous.
      final next = index[unix + 3600];
      (slots[date] ??= []).add(
        HourlyWeather(
          rawTime: time,
          time: time.toIso8601String().substring(11, 16),
          isDay: day,
          weatherCondition: condition,
          code: code.toInt(),
          temperature: '${degrees.round()}°C',
          degrees: degrees,
          feelsLike: read('apparent_temperature', i, min: -160, max: 120),
          rainMm: read('precipitation', next),
          rainPercent: read(
            'precipitation_probability',
            next,
            max: 100,
          )?.round(),
          windKmh: read('wind_speed_10m', i),
          gustKmh: read('wind_gusts_10m', next),
        ),
      );
    }
    if (slots.isNotEmpty) {
      return WeatherForecastGrouped(
        updatedAt: now,
        dailyWeather: List.unmodifiable([
          for (final MapEntry(key: date, value: visible) in slots.entries)
            DailyWeatherGrouped(
              date: date,
              sunrise: rise[date],
              sunset: set[date],
              weatherCondition: visible.first.weatherCondition,
              minTemperature: '${extremes[date]!.$1.round()}°C',
              maxTemperature: '${extremes[date]!.$2.round()}°C',
              hourlyWeather: List.unmodifiable(visible),
            ),
        ]),
      );
    }
  }
  throw const FormatException('Prévisions incomplètes.');
}
