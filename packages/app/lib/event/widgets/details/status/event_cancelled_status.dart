/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/widgets/details/status/event_details_status.dart';

import '../../../types/event_status_state.dart';
import 'confirm_publication.dart';

class EventCancelledStatus extends StatelessWidget {
  final int eventId;
  final bool canCancel;
  final bool isLoading;

  const EventCancelledStatus({
    super.key,
    required this.eventId,
    required this.canCancel,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return EventDetailsStatusBadge(
      status: EventStatusState.canceled,
      message: 'Évènement annulé',
      actionText: 'Republier',
      loading: isLoading,
      onAction:
          canCancel
              ? () {
                confirmPublication(context);
              }
              : null,
    );
  }
}
