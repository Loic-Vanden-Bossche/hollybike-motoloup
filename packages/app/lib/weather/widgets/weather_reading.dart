import 'package:hollybike/theme/holly_theme.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../types/weather_condition.dart';
import '../types/weather_forecast_grouped.dart';
import '../types/weather_risks.dart';
import 'weather_scenery.dart';

String weatherDate(DateTime time) =>
    DateFormat('EEE d MMM', 'fr_FR').format(time);

String rainAmount(double mm) =>
    '${mm.toStringAsFixed(1).replaceFirst('.', ',')} mm';

List<String> alertsAt(HourlyWeather h) => weatherRisks(
  code: h.code,
  temp: h.degrees,
  gust: h.gustKmh,
  rain: h.rainMm,
);

HourlyWeather? nextWarning(
  DailyWeatherGrouped day,
  HourlyWeather from, {
  DateTime? until,
}) => day.hourlyWeather
    .where(
      (hour) =>
          !hour.rawTime.isBefore(from.rawTime) &&
          (until == null || hour.rawTime.isBefore(until)) &&
          alertsAt(hour).isNotEmpty,
    )
    .firstOrNull;

/// Shared by the outing preview and the selected hour in the detail sheet.
class WeatherReading extends StatelessWidget {
  const WeatherReading({
    super.key,
    required this.place,
    required this.day,
    required this.hour,
    this.label,
  });

  final String place;
  final String? label;
  final DailyWeatherGrouped day;
  final HourlyWeather? hour;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final base = c.isClub ? c.primary : const Color(0xff091c27);
    final text = c.isClub ? c.onPrimary : Colors.white;
    final h = hour;
    final condition = h?.weatherCondition ?? day.weatherCondition;
    final daylight = h?.isDay ?? true;
    final animate =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    final stamp = h == null
        ? weatherDate(DateTime.parse(day.date))
        : '${weatherDate(h.rawTime)} · ${h.time}\u2060–\u2060${DateFormat.Hm().format(h.rawTime.add(const Duration(hours: 1)))}';
    return LayoutBuilder(
      builder: (context, box) {
        final enlarged =
            box.maxWidth < MediaQuery.textScalerOf(context).scale(240);
        return Stack(
          children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: animate
                    ? const Duration(milliseconds: 280)
                    : Duration.zero,
                child: WeatherScenery(
                  key: ValueKey((condition, daylight)),
                  condition: condition,
                  isDay: daylight,
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    stops: const [0, .45, 1],
                    colors: [
                      base.withValues(alpha: .95),
                      base.withValues(alpha: c.isClub ? .90 : .71),
                      enlarged
                          ? base.withValues(alpha: c.isClub ? .8 : .50)
                          : base.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 152),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  14,
                  enlarged ? 14 : box.maxWidth * .32,
                  14,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Row(
                      spacing: 5,
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          color: c.isClub
                              ? c.secondary
                              : const Color(0xff77f6d9),
                          size: 17,
                        ),
                        Expanded(
                          child: Text(
                            [?label, place].join(' · '),
                            maxLines: enlarged ? null : 2,
                            overflow: enlarged ? null : TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      stamp,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.isClub
                            ? c.onSurfaceVariant
                            : const Color(0xffdcf6f1),
                      ),
                    ),
                    if (h != null)
                      Wrap(
                        spacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            h.temperature,
                            key: const ValueKey('weather-temperature'),
                            style: TextStyle(
                              fontSize: 36,
                              height: 1.13,
                              letterSpacing: -1.6,
                              fontWeight: FontWeight.w800,
                              color: text,
                            ),
                          ),
                          if (h.feelsLike case final value?)
                            Text(
                              'Ressenti ${value.round()}°',
                              style: TextStyle(
                                fontSize: 12,
                                color: c.isClub
                                    ? c.onSurfaceVariant
                                    : const Color(0xffe6f4f3),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    Text(
                      getWeatherConditionLabel(condition),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        height: 1.2,
                        color: text,
                      ),
                    ),
                    if (h == null)
                      DefaultTextStyle(
                        style: TextStyle(fontSize: 13, color: text),
                        child: Wrap(
                          spacing: 10,
                          children: [
                            Text('Min. ${day.minTemperature}'),
                            Text('Max. ${day.maxTemperature}'),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class WeatherMetrics extends StatelessWidget {
  const WeatherMetrics(this.hour, {super.key});
  final HourlyWeather hour;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final precipitation = hour.rainPercent;
    final mm = hour.rainMm;
    final measures = [
      if (precipitation != null || mm != null)
        (
          Icons.water_drop_outlined,
          'Précip.',
          precipitation != null ? '$precipitation %' : rainAmount(mm!),
        ),
      if (hour.windKmh case final wind?)
        (Icons.air_rounded, 'Vent', '${wind.round()} km/h'),
      if (hour.gustKmh case final gust?)
        (Icons.wind_power_outlined, 'Rafales', '${gust.round()} km/h'),
    ];
    if (measures.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 2),
      child: LayoutBuilder(
        builder: (context, box) {
          final stacked =
              box.maxWidth <
              MediaQuery.textScalerOf(context).scale(91) * measures.length;
          return Wrap(
            runSpacing: 8,
            children: [
              for (final (icon, label, value) in measures)
                SizedBox(
                  width: stacked
                      ? box.maxWidth
                      : box.maxWidth / measures.length,
                  child: Flex(
                    direction: stacked ? Axis.horizontal : Axis.vertical,
                    spacing: stacked ? 10 : 4,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Icon(icon, color: c.secondary, size: 16),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: c.onPrimaryContainer,
                            ),
                          ),
                        ],
                      ),
                      if (stacked)
                        Expanded(
                          child: Text(
                            value,
                            style: theme.textTheme.titleSmall,
                            textAlign: TextAlign.end,
                          ),
                        )
                      else
                        Text(
                          value,
                          style: theme.textTheme.titleSmall,
                          textAlign: TextAlign.center,
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class WeatherNotice extends StatelessWidget {
  final HourlyWeather hour;
  final VoidCallback? onTap;
  const WeatherNotice(this.hour, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final risks = alertsAt(hour);
    if (risks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: c.tertiary.withValues(alpha: .11),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              spacing: 8,
              children: [
                Icon(Icons.warning_amber_rounded, color: c.tertiary, size: 20),
                Expanded(
                  child: Text(
                    '${hour.time} · ${risks.join(' · ')}',
                    style: TextStyle(
                      color: c.tertiary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: c.tertiary,
                    size: 18,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
