/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/widgets/details/status/event_details_status.dart';

import '../../../types/event_status_state.dart';
import 'confirm_publication.dart';

class EventPendingStatus extends StatelessWidget {
  final bool canPublish;
  final bool isLoading;

  const EventPendingStatus({
    super.key,
    required this.canPublish,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return EventDetailsStatusBadge(
      status: EventStatusState.pending,
      message: 'Brouillon',
      actionText: 'Publier',
      onAction: canPublish ? () => confirmPublication(context) : null,
      loading: isLoading,
    );
  }
}
