import 'dart:convert';

import 'package:hollybike/weather/types/weather_forecast_grouped.dart';
import 'package:hollybike/weather/types/weather_forecast_response.dart';
import 'package:http/http.dart' as http;

typedef _Key = ({Uri uri, DateTime first, DateTime until, int hour});

class _ForecastCache {
  final values = <_Key, WeatherForecastGrouped>{};
  final pending = <_Key, Future<WeatherForecastGrouped>>{};
}

/// Public forecasts for the planned location. This never uses the authenticated
/// app client, a device position, or details of the outing.
class WeatherForecastApi {
  static const daysAhead = 14;
  static const _ttl = Duration(minutes: 10);
  static final _shared = _ForecastCache();

  static bool fresh(DateTime updated, DateTime now) {
    final age = now.difference(updated);
    return !age.isNegative &&
        age < _ttl &&
        now.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour ==
            updated.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour;
  }

  final http.Client? _client;
  final DateTime Function() _now;
  final _ForecastCache _cache;

  WeatherForecastApi({http.Client? client, DateTime Function()? now})
    : _client = client,
      _now = now ?? DateTime.now,
      _cache = client == null && now == null ? _shared : _ForecastCache();

  Future<WeatherForecastGrouped> fetchWeatherForecast(
    double latitude,
    double longitude,
    DateTime startDate,
    DateTime endDate, {
    bool refresh = false,
  }) async {
    if (!(latitude.abs() <= 90 && longitude.abs() <= 180)) {
      throw const FormatException('Lieu invalide.');
    }
    final now = _now().toLocal();
    final start = startDate.toLocal();
    final end = endDate.toLocal();
    final base = start.isBefore(now) ? now : start;
    final first = DateTime(base.year, base.month, base.day);
    final limit = DateTime(now.year, now.month, now.day + daysAhead + 1);
    if (!first.isBefore(limit)) {
      throw const FormatException('Prévisions pas encore disponibles.');
    }
    final last = end.isBefore(first) ? first : end;
    final nextDay = DateTime(last.year, last.month, last.day + 1);
    final until = nextDay.isAfter(limit) ? limit : nextDay;
    // Include the measurement at the following midnight. For example, 00:00
    // provides the accumulated precipitation for the 23:00–00:00 slot.
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': latitude.toStringAsFixed(3),
      'longitude': longitude.toStringAsFixed(3),
      'hourly':
          'temperature_2m,apparent_temperature,weather_code,is_day,'
          'precipitation_probability,precipitation,wind_speed_10m,wind_gusts_10m',
      'daily': 'sunrise,sunset',
      'temperature_unit': 'celsius',
      'wind_speed_unit': 'kmh',
      'precipitation_unit': 'mm',
      'timeformat': 'unixtime',
      'timezone': 'UTC',
      'start_date': first.toUtc().toIso8601String().substring(0, 10),
      'end_date': until.toUtc().toIso8601String().substring(0, 10),
    });
    final key = (
      uri: uri,
      first: first,
      until: until,
      // Do not return yesterday's or the previous hour's visible slots.
      hour: now.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour,
    );
    final pending = _cache.pending[key];
    if (pending != null) return pending;
    _cache.values.removeWhere(
      (_, forecast) => !fresh(forecast.updatedAt!, now),
    );
    final cached = _cache.values[key];
    if (!refresh && cached != null) return cached;

    final request = _request(key);
    _cache.pending[key] = request;
    try {
      final result = await request;
      _cache.values.remove(key);
      _cache.values[key] = result;
      if (_cache.values.length > 12) {
        _cache.values.remove(_cache.values.keys.first);
      }
      return result;
    } finally {
      _cache.pending.remove(key);
    }
  }

  Future<WeatherForecastGrouped> _request(_Key key) async {
    final client = _client ?? http.Client();
    try {
      final response = await client
          .get(key.uri)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw const FormatException('Prévisions indisponibles.');
      }
      return decodeForecast(
        jsonDecode(utf8.decode(response.bodyBytes)),
        first: key.first,
        until: key.until,
        now: _now().toLocal(),
      );
    } finally {
      if (_client == null) client.close();
    }
  }
}
