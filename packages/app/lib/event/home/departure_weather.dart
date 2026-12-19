import 'dart:convert';

import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/weather/types/weather_condition.dart';
import 'package:http/http.dart' as http;

enum Sky { clear, cloud, mist, rain, snow, storm }

class DepartureWeather {
  final int degrees;
  final int code;
  const DepartureWeather(this.degrees, this.code);

  String get label => getWeatherConditionLabel(getWeatherCondition(code)!);
  Sky get sky => switch (code) {
    0 || 1 => Sky.clear,
    2 || 3 => Sky.cloud,
    45 || 48 => Sky.mist,
    >= 71 && <= 77 || 85 || 86 => Sky.snow,
    >= 95 => Sky.storm,
    _ => Sky.rain,
  };

  static DepartureWeather? read(Map data, DateTime when) {
    final hourly = data['hourly'];
    if (hourly is! Map) return null;
    final times = hourly['time'],
        codes = hourly['weather_code'],
        temps = hourly['temperature_2m'];
    if (times is! List || codes is! List || temps is! List) return null;
    final index = times.indexOf(
      (when.millisecondsSinceEpoch / 3600000).round() * 3600,
    );
    if (index < 0 || index >= codes.length || index >= temps.length) {
      return null;
    }
    final temp = temps[index], code = codes[index];
    if (temp is! num ||
        !temp.isFinite ||
        code is! int ||
        getWeatherCondition(code) == null) {
      return null;
    }
    return DepartureWeather(temp.round(), code);
  }

  /// A single public forecast for the planned start point, never the phone's GPS.
  static Future<DepartureWeather?> fetch(
    http.Client client,
    Position start,
    DateTime departure,
  ) async {
    final hour = DateTime.fromMillisecondsSinceEpoch(
      (departure.millisecondsSinceEpoch / 3600000).round() * 3600000,
      isUtc: true,
    );
    final day = hour.toIso8601String().substring(0, 10);
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': start.latitude.toStringAsFixed(3),
      'longitude': start.longitude.toStringAsFixed(3),
      'hourly': 'temperature_2m,weather_code',
      'timeformat': 'unixtime',
      'timezone': 'UTC',
      'start_date': day,
      'end_date': day,
    });
    final response = await client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;
    return read(jsonDecode(utf8.decode(response.bodyBytes)), departure);
  }
}
