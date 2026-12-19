import 'package:material_ui/material_ui.dart';

import '../types/event_summary.dart';
import 'trip.dart';

const bookingKinds = {
  'food': 'Restaurant',
  'stay': 'Hébergement',
  'other': 'Autre réservation',
};
const bookingIcons = {
  'food': Icons.restaurant_outlined,
  'stay': Icons.hotel_outlined,
  'other': Icons.confirmation_number_outlined,
};

class TripAgenda extends StatelessWidget {
  final TripDay day;
  final TripPlan plan;
  final bool heading;
  const TripAgenda({
    super.key,
    required this.day,
    required this.plan,
    this.heading = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final ordered = [...day.bookings]
      ..sort(
        (a, b) => (a.at?.millisecondsSinceEpoch ?? 1 << 53).compareTo(
          b.at?.millisecondsSinceEpoch ?? 1 << 53,
        ),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (heading) ...[
          Text(
            '${tripLabel(day.date)} · ${day.hours}',
            style: TextStyle(color: c.secondary, fontWeight: FontWeight.w700),
          ),
          Text(day.title, style: theme.textTheme.titleMedium),
          if (day.budget != null)
            Text('Budget · ${formatEventMoney(day.budget!)}'),
        ],
        for (final booking in ordered)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Icon(bookingIcons[booking.kind], color: c.secondary, size: 21),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 3,
                  children: [
                    Text(
                      [
                        if (booking.at != null) tripClock(booking.at!),
                        booking.name,
                      ].join(' · '),
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      '${bookingKinds[booking.kind]} · ${booking.confirmed ? 'Réservé' : 'À confirmer'}',
                      style: TextStyle(
                        fontSize: 13,
                        color: booking.confirmed ? c.secondary : c.tertiary,
                      ),
                    ),
                    if (booking.note.isNotEmpty)
                      SelectableText(
                        booking.note,
                        style: theme.textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ],
          ),
        if (day.rooms.isNotEmpty) ...[
          Text(
            plan.manager ? 'Répartition des chambres' : 'Ma chambre',
            style: theme.textTheme.titleSmall,
          ),
          for (final room in day.rooms)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Icon(Icons.bed_outlined, color: c.secondary, size: 21),
                Expanded(
                  child: Text(
                    '${room.name} · ${room.guests.map((key) => plan.members[key]).whereType<String>().join(', ')}',
                  ),
                ),
              ],
            ),
        ],
      ],
    );
  }
}
