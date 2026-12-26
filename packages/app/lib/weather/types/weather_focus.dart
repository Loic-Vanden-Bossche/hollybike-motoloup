import '../services/route_weather.dart';

/// One projected point and its ETA, shared by the forecast and radar.
/// The navigation track, GPX metadata and exact location stay on device.
class WeatherFocus {
  const WeatherFocus({
    required this.title,
    required this.name,
    required this.meters,
    required this.point,
    required this.passage,
    required this.lines,
    this.hours,
  });

  final String title, name;
  final double meters;
  final List<double> point;
  final int passage;
  final List<List<List<num>>> lines;
  final Map? hours;

  Future<Map<String, dynamic>> forecast(RouteWeather service) async {
    // Guidance only shares the approximate route point after an explicit tap.
    // Never use an unrelated sample when a closure is between weather stops.
    final stop = <String, dynamic>{
      'name': name,
      'meters': meters,
      'seconds': 0,
      'point': [for (final p in point) (p * 100).round() / 100],
      'hours': hours ?? const {},
    };
    final data = <String, dynamic>{
      'title': title,
      'timing': 'Passage estimé',
      'start': passage,
      'distance': meters,
      'duration': 0,
      'stops': [stop],
    };
    if (hours == null) {
      try {
        await service.forecast(data);
      } catch (_) {
        // Keep the actual location, road and radar accessible on an outage.
      }
    }
    stop['point'] = point;
    data['lines'] = lines;
    return data;
  }
}
