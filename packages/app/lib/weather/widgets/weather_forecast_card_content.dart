/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/journey/widgets/journey_position.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/weather/types/weather_condition.dart';
import 'package:hollybike/weather/widgets/weather_forecast_empty_card.dart';
import 'package:hollybike/weather/widgets/weather_forecast_modal.dart';
import 'package:lottie/lottie.dart';

import '../bloc/weather_forecast_bloc.dart';
import '../bloc/weather_forecast_event.dart';
import '../bloc/weather_forecast_state.dart';
import '../services/weather_forecast_api.dart';
import '../types/weather_forecast_grouped.dart';

class WeatherForecastCardContent extends StatelessWidget {
  final Position destination;
  final DateTime startDate;
  final DateTime? endDate;

  const WeatherForecastCardContent({
    super.key,
    required this.destination,
    required this.startDate,
    this.endDate,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => WeatherForecastBloc(
        weatherForecastApi: WeatherForecastApi(),
        destination: destination,
        startDate: startDate,
        endDate: endDate,
      )..add(FetchWeatherForecast()),
      child: BlocBuilder<WeatherForecastBloc, WeatherForecastState>(
        builder: (context, state) {
          final day = state.weatherForecast?.dailyWeather.firstOrNull;
          // Keep the last reading visible while the forecast sheet refreshes.
          final loading =
              day == null &&
              (state is WeatherForecastLoading ||
                  state is WeatherForecastInitial);
          return ContentReveal(
            ready: !loading,
            resize: true,
            revision: state is WeatherForecastFailure ? null : day,
            child: loading
                ? const SizedBox(
                    height: 110,
                    child: Center(child: CircularProgressIndicator()),
                  )
                : state is! WeatherForecastFailure && day != null
                ? WeatherForecastPreview(
                    destination: destination,
                    day: day,
                    onTap: () => _onTap(context),
                  )
                : WeatherForecastEmptyCard(
                    message: 'Prévisions indisponibles.',
                    onRetry: () => context.read<WeatherForecastBloc>().add(
                      FetchWeatherForecast(),
                    ),
                  ),
          );
        },
      ),
    );
  }

  void _onTap(BuildContext context) {
    showModalBottomSheet(
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      context: context,
      builder: (_) {
        return BlocProvider.value(
          value: BlocProvider.of<WeatherForecastBloc>(context),
          child: const WeatherForecastModal(),
        );
      },
    );
  }
}

class WeatherForecastPreview extends StatelessWidget {
  final Position destination;
  final DailyWeatherGrouped day;
  final VoidCallback onTap;

  const WeatherForecastPreview({
    super.key,
    required this.destination,
    required this.day,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.onPrimary.withValues(alpha: .12)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    JourneyPosition(pos: destination),
                    Text(
                      getWeatherConditionLabel(day.weatherCondition),
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        for (final text in [
                          'Max. ${day.maxTemperature}',
                          'Min. ${day.minTemperature}',
                        ])
                          Text(
                            text,
                            style: TextStyle(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (day.hourlyWeather.isNotEmpty)
                Lottie.asset(
                  getWeatherConditionLottiePath(
                    day.weatherCondition,
                    day.hourlyWeather.first.isDay,
                  ),
                  animate: !MediaQuery.disableAnimationsOf(context),
                  width: 54,
                  height: 54,
                ),
              Icon(
                Icons.chevron_right_rounded,
                color: scheme.secondary,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
