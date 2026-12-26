import 'package:flutter/foundation.dart';

@immutable
sealed class WeatherForecastEvent {
  const WeatherForecastEvent();
}

class FetchWeatherForecast extends WeatherForecastEvent {
  final bool refresh;
  const FetchWeatherForecast({this.refresh = false});
}
