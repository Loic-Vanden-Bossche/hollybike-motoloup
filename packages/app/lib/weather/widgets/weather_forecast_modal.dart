import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../bloc/weather_forecast_bloc.dart';
import '../bloc/weather_forecast_event.dart';
import '../bloc/weather_forecast_state.dart';
import '../services/weather_forecast_api.dart';
import '../types/weather_forecast_grouped.dart';
import '../types/weather_trip.dart';
import 'route_weather_screen.dart';
import 'radar_screen.dart';
import 'weather_forecast_empty_card.dart';
import 'weather_hours.dart';
import 'weather_reading.dart';

class RouteForecastAction extends StatelessWidget {
  const RouteForecastAction({super.key, required this.details});
  final EventDetails details;

  @override
  Widget build(BuildContext context) => RideAction(
    icon: Icons.route_outlined,
    label: 'Météo sur l’itinéraire',
    detail: MediaQuery.textScalerOf(context).scale(14) > 20
        ? null
        : const Text('Carte et horaires de passage'),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RouteWeatherScreen(details: details),
      ),
    ),
  );
}

Future<void> showForecast(
  BuildContext context,
  WeatherTrip trip, {
  WeatherForecastBloc? preview,
  DateTime? initialTime,
  int initialPlace = 0,
}) {
  final current = WeatherTrip(trip.details);
  final updated = preview?.state.weatherForecast?.updatedAt;
  if (preview != null &&
      !preview.isClosed &&
      updated != null &&
      !WeatherForecastApi.fresh(updated, current.now)) {
    preview.add(const FetchWeatherForecast());
  }
  return showRideSheet<void>(
    context: context,
    builder: (_) => WeatherForecastModal(
      trip: current,
      preview: preview,
      initialTime: initialTime,
      initialPlace: initialPlace,
    ),
  );
}

class WeatherForecastModal extends StatefulWidget {
  const WeatherForecastModal({
    super.key,
    required this.trip,
    this.preview,
    this.initialTime,
    this.initialPlace = 0,
  });
  final DateTime? initialTime;
  final int initialPlace;
  final WeatherTrip trip;
  final WeatherForecastBloc? preview;

  @override
  State<WeatherForecastModal> createState() => _WeatherForecastModalState();
}

class _WeatherForecastModalState extends State<WeatherForecastModal> {
  late final _api = widget.preview?.weatherForecastApi ?? WeatherForecastApi();
  late int _place = widget.initialPlace;
  late DateTime _time = widget.initialTime ?? widget.trip.reference;

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final point = trip.places[_place];
    final preview = widget.preview;
    final body = BlocBuilder<WeatherForecastBloc, WeatherForecastState>(
      builder: (context, state) => _content(context, state, point),
    );
    // Reuse the live forecast while the preview is mounted. Changing location
    // creates a new subscription so a late reply cannot replace another place.
    if (_place == 0 && preview != null && !preview.isClosed) {
      return BlocProvider.value(value: preview, child: body);
    }
    return BlocProvider(
      key: ValueKey(point),
      create: (_) => WeatherForecastBloc(
        weatherForecastApi: _api,
        destination: point.position,
        startDate: trip.start,
        endDate: trip.end,
      )..add(FetchWeatherForecast()),
      child: body,
    );
  }

  Widget _content(
    BuildContext context,
    WeatherForecastState state,
    WeatherPlace place,
  ) {
    final trip = widget.trip;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final bloc = context.read<WeatherForecastBloc>();
    final loading =
        state is WeatherForecastLoading || state is WeatherForecastInitial;
    final result = state.weatherForecast;
    void reload() => bloc.add(FetchWeatherForecast(refresh: true));
    final location = weatherPlaceName(place.position);
    return RefreshIndicator(
      color: c.secondary,
      onRefresh: () async {
        if (!loading) reload();
        await bloc.firstWhenNotLoading;
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        children: [
          RideSheetHeader(
            title:
                MediaQuery.sizeOf(context).width <
                    MediaQuery.textScalerOf(context).scale(320)
                ? 'Météo'
                : 'Météo de la sortie',
            trailing: IconButton(
              tooltip: 'Actualiser la météo',
              onPressed: loading ? null : reload,
              icon: loading
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        color: c.secondary,
                        strokeWidth: 2,
                      ),
                    )
                  : Icon(Icons.refresh_rounded, color: c.secondary),
            ),
          ),
          if (trip.places.length > 1)
            _Choices(
              values: [
                for (final p in trip.places)
                  trip.places.length <= 3 &&
                          trip.places
                                  .where((item) => item.label == p.label)
                                  .length ==
                              1
                      ? p.label
                      : '${p.label} · ${weatherPlaceName(p.position)}',
              ],
              selected: _place,
              onSelect: (i) => setState(() => _place = i),
            ),
          if (result == null)
            WeatherForecastEmptyCard(
              message: loading
                  ? 'Prévisions à $location…'
                  : 'Météo indisponible à $location.',
              onRetry: loading ? null : reload,
            )
          else ...[
            if (state is WeatherForecastFailure)
              WeatherForecastEmptyCard(
                message: 'Échec de l’actualisation. Les dernières prévisions restent visibles.',
                onRetry: reload,
              ),
            ContentReveal(
              animateOnMount: true,
              revision: result,
              child: _forecast(context, result, place),
            ),
          ],
          const SizedBox(height: 12),
          Material(
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            color: c.primary,
            child: Column(
              children: [
                RadarAction(trip: trip, place: _place),
                if (trip.route) ...[
                  Divider(
                    height: 1,
                    indent: 60,
                    color: c.onPrimary.withValues(alpha: .1),
                  ),
                  RouteForecastAction(details: trip.details),
                ],
              ],
            ),
          ),
          if (result != null)
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Text(
                [
                  'Open-Meteo',
                  if (result.updatedAt case final time?)
                    'Mise à jour à ${DateFormat.Hm().format(time)}',
                  'Heure du téléphone',
                ].join(' · '),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.onPrimaryContainer, fontSize: 11.5),
              ),
            ),
        ],
      ),
    );
  }

  Widget _forecast(
    BuildContext context,
    WeatherForecastGrouped result,
    WeatherPlace place,
  ) {
    final days = result.dailyWeather;
    final date = _time.toIso8601String().substring(0, 10);
    final day = days.firstWhere(
      (d) => d.date == date,
      orElse: () => days.first,
    );
    final hours = day.hourlyWeather;
    final match = weatherAt(hours, _time);
    final hour =
        match ??
        hours.where((h) => h.rawTime.isAfter(_time)).firstOrNull ??
        hours.lastOrNull;
    final c = Theme.of(context).colorScheme;
    void choose(HourlyWeather h) => setState(() => _time = h.rawTime);
    final risk = hour == null ? null : nextWarning(day, hour);
    final at = widget.trip.referenceFor(result.updatedAt);
    final reference = weatherAt(hours, at);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (days.length > 1)
          _Choices(
            values: [
              for (final d in days)
                capitalize(weatherDate(DateTime.parse(d.date))),
            ],
            selected: days.indexOf(day),
            onSelect: (i) {
              final date = DateTime.parse(days[i].date);
              setState(
                () => _time = DateTime(
                  date.year,
                  date.month,
                  date.day,
                  _time.hour,
                  _time.minute,
                ),
              );
            },
          ),
        if (match == null && hour != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Créneau indisponible. Voici la prévision de ${hour.time}.',
              style: TextStyle(color: c.tertiary, fontSize: 13),
            ),
          ),
        Material(
          color: c.primary,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WeatherReading(
                place: weatherPlaceName(place.position),
                label: widget.trip.places.length == 1 ? place.label : null,
                day: day,
                hour: hour,
              ),
              if (hour != null) ...[
                WeatherMetrics(hour),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 12),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      if (hour.rainMm case final mm?)
                        _Detail(
                          Icons.grain_rounded,
                          '${rainAmount(mm)} en 1 h',
                        ),
                      _Detail(Icons.arrow_downward_rounded, day.minTemperature),
                      _Detail(Icons.arrow_upward_rounded, day.maxTemperature),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (risk != null)
          WeatherNotice(risk, onTap: risk == hour ? null : () => choose(risk)),
        if (hour != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                Text(
                  'Heure par heure',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (reference != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => choose(reference),
                    child: Text(
                      widget.trip.start == at && at.isAfter(widget.trip.now)
                          ? 'Départ · ${DateFormat.Hm().format(widget.trip.start)}'
                          : 'Maintenant',
                    ),
                  ),
              ],
            ),
          ),
          WeatherHours(
            key: ValueKey(day.date),
            hours: hours,
            selected: hour,
            onSelect: choose,
          ),
        ],
        if (day.sunrise != null || day.sunset != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 12,
              runSpacing: 6,
              children: [
                if (day.sunrise case final time?)
                  _Detail(
                    Icons.wb_twilight_rounded,
                    'Lever ${DateFormat.Hm().format(time)}',
                  ),
                if (day.sunset case final time?)
                  _Detail(
                    Icons.nights_stay_outlined,
                    'Coucher ${DateFormat.Hm().format(time)}',
                  ),
              ],
            ),
          ),
        if (hour == null)
          Text(
            'Détail horaire indisponible.',
            style: TextStyle(color: c.onPrimaryContainer),
          ),
      ],
    );
  }
}

class _Detail extends StatelessWidget {
  final IconData icon;
  final String value;
  const _Detail(this.icon, this.value);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Icon(icon, size: 16, color: c.onPrimaryContainer),
        Flexible(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: c.onPrimaryContainer,
            ),
          ),
        ),
      ],
    );
  }
}

class _Choices extends StatelessWidget {
  const _Choices({
    required this.values,
    required this.selected,
    required this.onSelect,
  });
  final List<String> values;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          for (final (i, name) in values.indexed)
            Builder(
              builder: (ctx) => ChoiceChip(
                selected: i == selected,
                showCheckmark: false,
                label: Text(name),
                onSelected: (_) {
                  Scrollable.of(
                    ctx,
                    axis: Axis.horizontal,
                  ).position.ensureVisible(
                    ctx.findRenderObject()!,
                    alignment: .5,
                    duration: MediaQuery.disableAnimationsOf(ctx)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                  );
                  onSelect(i);
                },
              ),
            ),
        ],
      ),
    ),
  );
}
