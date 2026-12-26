import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../types/weather_condition.dart';
import '../types/weather_forecast_grouped.dart';
import 'weather_scenery.dart';

/// The selected hour stays in view on first display and after a warning or
/// departure shortcut. Swiping the strip alone never changes the reading.
class WeatherHours extends StatefulWidget {
  final List<HourlyWeather> hours;
  final HourlyWeather selected;
  final ValueChanged<HourlyWeather> onSelect;

  const WeatherHours({
    super.key,
    required this.hours,
    required this.selected,
    required this.onSelect,
  });
  @override
  State<WeatherHours> createState() => _WeatherHoursState();
}

class _WeatherHoursState extends State<WeatherHours> {
  ScrollController? _scroll;
  double? _lastOffset;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      final motion = !MediaQuery.disableAnimationsOf(context);
      final count = (box.maxWidth / (12 + scaler.scale(52))).floor().clamp(
        1,
        7,
      );
      final extent = box.maxWidth / count;
      final index = widget.hours.indexOf(widget.selected);
      final offset = ((index - count ~/ 2) * extent)
          .clamp(
            0.0,
            math.max(0.0, widget.hours.length * extent - box.maxWidth),
          )
          .toDouble();
      _scroll ??= ScrollController(
        initialScrollOffset: offset,
        keepScrollOffset: false,
      );
      if (_lastOffset != null && _lastOffset != offset) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final scroll = _scroll!;
          if (!mounted || !scroll.hasClients || _lastOffset != offset) return;
          if (!motion) {
            scroll.jumpTo(offset);
          } else {
            scroll.animateTo(
              offset,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
            );
          }
        });
      }
      _lastOffset = offset;
      final showRain = widget.hours.any((h) => h.rainPercent != null);
      final c = Theme.of(context).colorScheme;
      return SizedBox(
        height: 66 + scaler.scale(showRain ? 53 : 36),
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          controller: _scroll,
          itemCount: widget.hours.length,
          itemExtent: extent,
          itemBuilder: (context, i) {
            final hour = widget.hours[i];
            final selected = hour == widget.selected;
            final rain = hour.rainPercent;
            final color = selected ? c.secondary : c.onPrimary;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Semantics(
                button: true,
                selected: selected,
                label: [
                  hour.time,
                  getWeatherConditionLabel(hour.weatherCondition),
                  hour.temperature,
                  if (rain != null) 'Précipitations $rain %',
                ].join(', '),
                child: AnimatedContainer(
                  duration: motion
                      ? const Duration(milliseconds: 180)
                      : Duration.zero,
                  decoration: BoxDecoration(
                    color: selected ? c.secondaryContainer : c.primary,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected
                          ? c.secondary
                          : c.outlineVariant.withValues(alpha: .25),
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => widget.onSelect(hour),
                      child: ExcludeSemantics(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Text(
                              hour.time,
                              style: TextStyle(
                                fontSize: 12,
                                color: color,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            WeatherGlyph(
                              condition: hour.weatherCondition,
                              isDay: hour.isDay,
                              size: 27,
                            ),
                            Text(
                              hour.temperature.replaceFirst('°C', '°'),
                              style: TextStyle(
                                fontSize: 16,
                                color: c.onPrimary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (showRain)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                spacing: 2,
                                children: [
                                  if (rain != null)
                                    Icon(
                                      Icons.water_drop_rounded,
                                      size: 12,
                                      color: c.secondary,
                                    ),
                                  Flexible(
                                    child: Text(
                                      rain == null ? '—' : '$rain %',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: c.onPrimaryContainer,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}
