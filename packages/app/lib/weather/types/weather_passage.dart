import 'weather_risks.dart';

/// UTC slot shared by the itinerary, road inspection and guidance. For a
/// 10:00–11:00 passage, 10:00 supplies the weather code, but the accumulated
/// rain and peak gust are reported at 11:00, even for a 10:00 sharp start.
class WeatherPassage {
  final Map hours;
  final int time;
  WeatherPassage(this.hours, this.time);

  late final start = time ~/ 3600 * 3600;
  late final end = start + 3600;
  int _index(int at) {
    final times = hours['time'];
    return times is List ? times.indexOf(at) : -1;
  }

  late final _lower = _index(start);
  late final _upper = _index(end);
  double? _read(String key, int index) {
    final values = hours[key];
    final v = index >= 0 && values is List
        ? values.elementAtOrNull(index)
        : null;
    return v is num && v.isFinite ? v.toDouble() : null;
  }

  double? _between(String key) {
    final a = _read(key, _lower);
    if (time == start || a == null) return a;
    final b = _read(key, _upper);
    return b == null ? null : a + (b - a) * ((time - start) / 3600);
  }

  double? _amount(String key) {
    final n = _read(key, _upper);
    return n != null && n >= 0 ? n : null;
  }

  late final temperature = _between('temperature_2m');
  late final wind = _between('wind_speed_10m');
  late final code = _read('weather_code', _lower)?.toInt();
  late final day = _read('is_day', _lower) != 0;
  late final gust = _amount('wind_gusts_10m');
  late final rain = _amount('precipitation');
  late final probability = _amount('precipitation_probability');
  late final risks = weatherRisks(
    code: code,
    temp: temperature,
    gust: gust,
    rain: rain,
  );
}
