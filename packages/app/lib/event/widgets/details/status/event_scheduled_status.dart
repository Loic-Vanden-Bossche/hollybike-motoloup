/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loic Vanden Bossche
*/
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/widgets/details/status/event_details_status.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';

import '../../../../shared/utils/dates.dart';
import '../../../types/event_status_state.dart';

class EventScheduledStatus extends StatefulWidget {
  final EventDetails eventDetails;
  final bool isLoading;

  const EventScheduledStatus({
    super.key,
    required this.eventDetails,
    required this.isLoading,
  });

  @override
  State<EventScheduledStatus> createState() => _EventScheduledStatusState();
}

class _EventScheduledStatusState extends State<EventScheduledStatus> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    return EventDetailsStatusBadge(
      loading: _loading || widget.isLoading,
      event: widget.eventDetails.event,
      status: EventStatusState.scheduled,
      message: fromDateToDuration(widget.eventDetails.event.startDate),
      actionText: 'Ajouter au calendrier',
      onAction: _onAddToCalendar,
    );
  }

  Future<void> _onAddToCalendar() async {
    setState(() {
      _loading = true;
    });

    try {
      final event = widget.eventDetails.event;
      await const MethodChannel('com.hollybike/system').invokeMethod<void>(
        'calendar',
        {
          'title': event.name,
          'description': event.description,
          'location': widget.eventDetails.journey?.readablePartialLocation,
          'start': event.startDate.millisecondsSinceEpoch,
          'end': _endDate().millisecondsSinceEpoch,
        },
      );
    } catch (_) {
      if (mounted) {
        Toast.showErrorToast(context, 'Impossible d’ouvrir le calendrier');
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  DateTime _endDate() {
    return widget.eventDetails.event.endDate ??
        widget.eventDetails.event.startDate.add(const Duration(hours: 4));
  }
}
