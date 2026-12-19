/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loic Vanden Bossche
*/
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart' show SessionKey;
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/widgets/details/status/event_details_status.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';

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
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    _readCalendarHint();
  }

  Future<void> _readCalendarHint() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) setState(() => _prefs = prefs);
    } catch (_) {
      // The calendar intent still works when local hints aren't available.
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.eventDetails.event;
    final (session, copy) = context
        .select<OfflineLibrary?, (SessionKey?, DateTime?)>(
          (library) => (library?.session, library?.packs[event.id]?.date),
        );
    final key = session == null
        ? null
        : 'calendar.${accountFolder(session)}.${event.id}';
    // Android confirms opening the editor, never whether the rider saved it.
    final previous =
        (key == null ? null : _prefs?.getInt(key)) ??
        copy?.millisecondsSinceEpoch;
    final moved =
        previous != null && previous != event.startDate.millisecondsSinceEpoch;
    return EventDetailsStatusBadge(
      loading: _loading || widget.isLoading,
      event: widget.eventDetails.event,
      status: EventStatusState.scheduled,
      message: moved ? 'Départ modifié' : null,
      actionText: moved ? 'Voir le nouvel horaire' : 'Ajouter au calendrier',
      onAction: () => _onAddToCalendar(key, moved ? previous : null),
    );
  }

  Future<void> _onAddToCalendar(String? key, int? previous) async {
    final event = widget.eventDetails.event;
    if (previous != null) {
      final local = MaterialLocalizations.of(context);
      String format(DateTime date) =>
          '${local.formatShortDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}';
      final accepted = await showGlassConfirmationDialog(
        context: context,
        title: 'Nouvel horaire de départ',
        message:
            'Avant · ${format(DateTime.fromMillisecondsSinceEpoch(previous))}\n'
            'Maintenant · ${format(event.startDate.toLocal())}\n\n'
            'Le calendrier proposera une nouvelle entrée. Si vous aviez enregistré l’ancien horaire, pensez à le retirer.',
        confirmLabel: 'Ouvrir le calendrier',
      );
      if (!mounted || accepted != true || event != widget.eventDetails.event) {
        return;
      }
    }
    setState(() {
      _loading = true;
    });

    try {
      await const MethodChannel('com.hollybike/system')
          .invokeMethod<void>('calendar', {
            'title': event.name,
            'description': event.description,
            'location': widget.eventDetails.journey?.readablePartialLocation,
            'start': event.startDate.millisecondsSinceEpoch,
            'end': _endDate().millisecondsSinceEpoch,
          });
      if (key != null) {
        try {
          final prefs = _prefs ?? await SharedPreferences.getInstance();
          await prefs.setInt(key, event.startDate.millisecondsSinceEpoch);
          _prefs = prefs;
        } catch (_) {
          // A storage error doesn't invalidate a successful Android intent.
        }
      }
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
