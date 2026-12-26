import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

import '../bloc/weather_forecast_bloc.dart';
import '../bloc/weather_forecast_event.dart';
import '../bloc/weather_forecast_state.dart';
import '../services/weather_forecast_api.dart';
import '../types/weather_forecast_grouped.dart';
import '../types/weather_trip.dart';
import 'weather_forecast_empty_card.dart';
import 'weather_forecast_modal.dart';
import 'weather_reading.dart';

class WeatherForecastCardContent extends StatelessWidget {
  final WeatherTrip trip;
  final WeatherForecastApi? api;

  const WeatherForecastCardContent({super.key, required this.trip, this.api});

  @override
  Widget build(BuildContext context) {
    final point = trip.places.first;
    return BlocProvider(
      create: (_) => WeatherForecastBloc(
        weatherForecastApi: api ?? WeatherForecastApi(),
        destination: point.position,
        startDate: trip.start,
        endDate: trip.end,
      )..add(FetchWeatherForecast()),
      child: BlocBuilder<WeatherForecastBloc, WeatherForecastState>(
        builder: (context, state) {
          final bloc = context.read<WeatherForecastBloc>();
          final day = state.weatherForecast?.dailyWeather.firstOrNull;
          final loading = day == null && state is! WeatherForecastFailure;
          return ContentReveal(
            ready: !loading,
            resize: true,
            revision: day,
            child: day != null
                ? WeatherForecastPreview(
                    destination: point.position,
                    day: day,
                    label: point.label,
                    reference: trip.referenceFor(
                      state.weatherForecast?.updatedAt,
                    ),
                    until: trip.end,
                    onWarning: (hour) => showForecast(
                      context,
                      trip,
                      preview: bloc,
                      initialTime: hour.rawTime,
                    ),
                    stale: state is WeatherForecastFailure,
                    onTap: () => showForecast(context, trip, preview: bloc),
                  )
                : Column(
                    children: [
                      WeatherForecastEmptyCard(
                        loading: loading,
                        message: loading
                            ? 'Météo à ${weatherPlaceName(point.position)}…'
                            : 'Météo indisponible à ${weatherPlaceName(point.position)}.',
                        onRetry: loading
                            ? null
                            : () =>
                                  bloc.add(FetchWeatherForecast(refresh: true)),
                      ),
                      if (!loading && trip.places.length > 1)
                        TextButton.icon(
                          icon: const Icon(Icons.place_outlined),
                          label: const Text('Consulter un autre lieu'),
                          onPressed: () => showForecast(
                            context,
                            trip,
                            preview: bloc,
                            initialPlace: 1,
                          ),
                        ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class WeatherForecastPreview extends StatelessWidget {
  final Position destination;
  final DailyWeatherGrouped day;
  final String? label;
  final DateTime? reference;
  final DateTime? until;
  final ValueChanged<HourlyWeather>? onWarning;
  final bool stale;
  final VoidCallback onTap;

  const WeatherForecastPreview({
    super.key,
    required this.destination,
    required this.day,
    required this.onTap,
    this.label,
    this.reference,
    this.until,
    this.onWarning,
    this.stale = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final hour = reference == null
        ? day.hourlyWeather.firstOrNull
        : weatherAt(day.hourlyWeather, reference!);
    final warning = hour == null ? null : nextWarning(day, hour, until: until);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WeatherReading(
              place: weatherPlaceName(destination),
              label: label,
              day: day,
              hour: hour,
            ),
            if (hour != null) ...[
              WeatherMetrics(hour),
              if (warning != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: WeatherNotice(
                    warning,
                    onTap: onWarning == null ? null : () => onWarning!(warning),
                  ),
                ),
            ],
            if (stale || hour == null && day.hourlyWeather.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                child: Text(
                  stale
                      ? 'Actualisation impossible · Dernières prévisions reçues'
                      : 'Prévision manquante pour cet horaire.',
                  style: TextStyle(color: c.tertiary, fontSize: 13),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                spacing: 10,
                children: [
                  Icon(Icons.schedule_rounded, size: 19, color: c.secondary),
                  Expanded(
                    child: Text(
                      'Prévisions heure par heure',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: c.secondary),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: c.secondary,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
