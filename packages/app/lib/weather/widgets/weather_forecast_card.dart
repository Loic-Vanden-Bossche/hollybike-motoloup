import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/conditions/road_check_button.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../services/weather_forecast_api.dart';
import '../types/weather_trip.dart';
import 'route_weather_screen.dart';
import 'radar_screen.dart';
import 'weather_forecast_card_content.dart';
import 'weather_forecast_empty_card.dart';
import 'weather_forecast_modal.dart';

class WeatherForecastCard extends StatelessWidget {
  final EventDetails eventDetails;
  final WeatherForecastApi? api;
  const WeatherForecastCard({super.key, required this.eventDetails, this.api});

  static bool canShow(EventDetails details) => WeatherTrip(details).visible;

  /// Same entry from the home shortcut, with the route as a fallback for
  /// outings that have a track but no named locations.
  static Future<void> open(BuildContext context, EventDetails details) async {
    final trip = WeatherTrip(details);
    if (!trip.visible || trip.early) return;
    if (trip.places.isNotEmpty) {
      await showForecast(context, trip);
    } else if (trip.route) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RouteWeatherScreen(details: details),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = WeatherTrip(eventDetails);
    if (!trip.visible) return const SizedBox.shrink();
    return RideActions(
      children: [
        if (trip.early)
          WeatherForecastEmptyCard(
            message:
                "Prévisions à partir du ${DateFormat('d MMMM', 'fr_FR').format(trip.availableFrom)}.",
          )
        else if (trip.places.isNotEmpty)
          WeatherForecastCardContent(
            key: ValueKey((trip.places.first.position, trip.start, trip.end)),
            trip: trip,
            api: api,
          ),
        RadarAction(trip: trip),
        if (trip.route) RouteForecastAction(details: eventDetails),
        if (trip.check) RoadCheckButton.event(eventDetails),
      ],
    );
  }
}
