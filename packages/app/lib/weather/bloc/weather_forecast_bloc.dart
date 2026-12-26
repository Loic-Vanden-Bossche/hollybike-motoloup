import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/weather/bloc/weather_forecast_event.dart';
import 'package:hollybike/weather/bloc/weather_forecast_state.dart';
import 'package:hollybike/weather/services/weather_forecast_api.dart';

class WeatherForecastBloc
    extends Bloc<WeatherForecastEvent, WeatherForecastState> {
  final DateTime startDate;
  final DateTime? endDate;
  final Position destination;
  final WeatherForecastApi weatherForecastApi;

  WeatherForecastBloc({
    required this.weatherForecastApi,
    required this.startDate,
    required this.destination,
    this.endDate,
  }) : super(WeatherForecastInitial()) {
    on<FetchWeatherForecast>(_onFetchWeatherForecast);
  }

  Future<void> _onFetchWeatherForecast(
    FetchWeatherForecast event,
    Emitter<WeatherForecastState> emit,
  ) async {
    if (state is WeatherForecastLoading) return;
    emit(WeatherForecastLoading(state));
    try {
      final result = await weatherForecastApi.fetchWeatherForecast(
        destination.latitude,
        destination.longitude,
        startDate,
        endDate ?? startDate,
        refresh: event.refresh,
      );
      if (emit.isDone) return;
      if (result.dailyWeather.isEmpty) {
        emit(WeatherForecastFailure(state, errorMessage: 'Aucune donnée'));
        return;
      }
      emit(WeatherForecastSuccess(state.copyWith(weatherForecast: result)));
    } catch (_) {
      if (!emit.isDone) {
        emit(
          WeatherForecastFailure(
            state,
            errorMessage: 'Prévisions indisponibles.',
          ),
        );
      }
    }
  }

  Future<WeatherForecastState> get firstWhenNotLoading => stream.firstWhere(
    (s) => s is! WeatherForecastLoading,
    orElse: () => state,
  );
}
