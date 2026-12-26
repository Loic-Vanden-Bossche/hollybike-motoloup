import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/weather/types/weather_condition.dart';
import 'package:hollybike/weather/services/weather_forecast_api.dart';
import 'package:hollybike/weather/types/weather_trip.dart';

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

  static Future<DepartureWeather?> fetch(
    WeatherForecastApi api,
    Position start,
    DateTime departure, [
    DateTime? end,
  ]) async {
    final result = await api.fetchWeatherForecast(
      start.latitude,
      start.longitude,
      departure,
      end ?? departure,
    );
    final slot = weatherAt(
      result.dailyWeather.expand((d) => d.hourlyWeather),
      departure,
    );
    if (slot?.code == null || slot?.degrees == null) return null;
    return DepartureWeather(slot!.degrees!.round(), slot.code!);
  }
}
