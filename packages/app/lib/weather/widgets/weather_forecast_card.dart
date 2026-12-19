/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:intl/intl.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card_content.dart';
import 'package:hollybike/weather/widgets/weather_forecast_empty_card.dart';

class WeatherForecastCard extends StatelessWidget {
  final EventDetails eventDetails;

  const WeatherForecastCard({super.key, required this.eventDetails});

  @override
  Widget build(BuildContext context) {
    final destination = eventDetails.journey?.destination;

    if (destination == null) {
      return const SizedBox.shrink();
    }

    final event = eventDetails.event;
    final start = event.startDate.toLocal();
    final available = DateTime(start.year, start.month, start.day - 5);
    if (DateTime.now().isBefore(available)) {
      final date = DateFormat('d MMMM', 'fr_FR').format(available);
      return WeatherForecastEmptyCard(
        message: 'Prévisions disponibles à partir du $date.',
      );
    }
    return WeatherForecastCardContent(
      key: ValueKey((destination, start, event.endDate)),
      destination: destination,
      startDate: start,
      endDate: event.endDate?.toLocal(),
    );
  }
}
