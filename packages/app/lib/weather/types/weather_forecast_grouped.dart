import 'package:flutter/foundation.dart';

import 'weather_condition.dart';

@immutable
class WeatherForecastGrouped {
  const WeatherForecastGrouped({required this.dailyWeather, this.updatedAt});

  final List<DailyWeatherGrouped> dailyWeather;
  final DateTime? updatedAt;
}

@immutable
class DailyWeatherGrouped {
  const DailyWeatherGrouped({
    required this.date,
    required this.maxTemperature,
    required this.minTemperature,
    required this.weatherCondition,
    required this.hourlyWeather,
    this.sunrise,
    this.sunset,
  });

  final String date;
  final String maxTemperature;
  final String minTemperature;
  final WeatherCondition weatherCondition;
  final List<HourlyWeather> hourlyWeather;
  final DateTime? sunrise;
  final DateTime? sunset;
}

@immutable
class HourlyWeather {
  const HourlyWeather({
    required this.time,
    required this.rawTime,
    required this.temperature,
    required this.weatherCondition,
    required this.isDay,
    this.code,
    this.degrees,
    this.feelsLike,
    this.rainMm,
    this.rainPercent,
    this.windKmh,
    this.gustKmh,
  });

  final String time;
  final DateTime rawTime;
  final String temperature;
  final WeatherCondition weatherCondition;
  final bool isDay;
  final int? code;
  final double? degrees;
  final double? feelsLike;
  final double? rainMm;
  final int? rainPercent;
  final double? windKmh;
  final double? gustKmh;
}
