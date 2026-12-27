import 'dart:convert';
import 'dart:io';

import '../../../packages/app/lib/weather/types/weather_passage.dart';

// Replay the forecast with an afternoon shower. The product classifies
// the conditions for the nine departure slots of RouteWeatherScreen.
void main() {
  final file = File(
    'marketing/output/presentation-client/raw/maps/studio.json',
  );
  final data = jsonDecode(file.readAsStringSync());
  final weather = data['weather'];
  for (final stop in weather['stops']) {
    final hours = stop['hours'];
    final warnings = <String, String>{};
    if (stop['name'] == 'Tunnel du Galibier') {
      for (var i = 8; i < hours['time'].length; i++) {
        hours['wind_gusts_10m'][i] = 62;
        hours['precipitation'][i] = 5.2;
      }
    }
    for (var offset = -7200; offset <= 7200; offset += 1800) {
      final time = weather['start'] + stop['seconds'] + offset;
      final risks = WeatherPassage(hours, time).risks;
      if (risks.isNotEmpty) warnings['$time'] = risks.join(' · ');
    }
    stop['warnings'] = warnings;
  }
  file.writeAsStringSync(jsonEncode(data));
}
