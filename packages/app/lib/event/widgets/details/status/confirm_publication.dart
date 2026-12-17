import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/shared/utils/dates.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';

Future<void> confirmPublication(BuildContext context) async {
  final bloc = context.read<EventDetailsBloc>();
  final details = bloc.state.eventDetails;
  if (details == null || !details.isOrganizer) return;
  final event = details.event;
  if (!event.startDate.isAfter(DateTime.now())) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Modifiez la date de départ avant de publier cette sortie.',
        ),
      ),
    );
    return;
  }
  final restore = event.status == EventStatusState.canceled;
  final confirmed = await showGlassConfirmationDialog(
    context: context,
    title: restore ? 'Republier la sortie ?' : 'Publier la sortie ?',
    message: [
      event.name,
      'Départ ${formatReadableDate(event.startDate)}',
      event.endDate == null
          ? 'Fin non précisée'
          : 'Fin ${formatReadableDate(event.endDate!)}',
      details.journeySteps.isEmpty
          ? 'Aucun itinéraire'
          : '${details.journeySteps.length} étape(s)',
      event.budget == null
          ? 'Budget non renseigné'
          : formatEventMoney(event.budget!),
      if (event.description == null) 'Description non renseignée',
      if (restore)
        'Les inscriptions seront conservées et les participants prévenus.',
    ].join('\n'),
    confirmLabel: restore ? 'Republier' : 'Publier',
  );
  if (confirmed == true && context.mounted) bloc.add(PublishEvent());
}
