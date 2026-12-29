/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loic Vanden Bossche
*/
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/event/polls/ride_poll.dart';
import 'package:hollybike/event/widgets/event_form/event_form.dart';
import 'package:hollybike/ui/widgets/modal/glass_bottom_modal.dart';

class EventFormModal extends StatelessWidget {
  static void edit(BuildContext context, Event event) {
    final bloc = context.read<EventDetailsBloc>();
    Future<bool> onEdit(EventFormData data) async {
      if (bloc.isClosed || bloc.state is EventOperationInProgress) return false;
      final result = bloc.stream.firstWhere(
        (s) => s is EventOperationSuccess || s is EventOperationFailure,
      );
      bloc.add(EditEvent(formData: data));
      return await result is EventOperationSuccess;
    }

    showModalBottomSheet<void>(
      context: context,
      enableDrag: false,
      isDismissible: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) {
        return EventFormModal(
          canEditDates: event.status != EventStatusState.now,
          enforceNoPastDates:
              event.status == EventStatusState.finished ||
              event.status == EventStatusState.canceled,
          initialData: EventFormData(
            name: event.name,
            activity: event.activity,
            sectionId: event.sectionId,
            description: event.description,
            startDate: event.startDate,
            endDate: event.endDate,
          ),
          onSubmit: onEdit,
          submitButtonText: 'Sauvegarder',
        );
      },
    );
  }

  final Future<bool> Function(EventFormData) onSubmit;
  final String submitButtonText;
  final ValueChanged<PollProposal>? onPoll;
  final EventFormData? initialData;
  final bool canEditDates;
  final bool enforceNoPastDates;

  const EventFormModal({
    super.key,
    required this.onSubmit,
    required this.submitButtonText,
    this.initialData,
    this.onPoll,
    this.canEditDates = true,
    this.enforceNoPastDates = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: GlassBottomModal(
      maxContentHeight: MediaQuery.sizeOf(context).height * .85,
      child: EventForm(
        canEditDates: canEditDates,
        enforceNoPastDates: enforceNoPastDates,
        submitButtonText: submitButtonText,
        initialData: initialData,
        onSubmit: onSubmit,
        onPoll: onPoll,
      ),
    ),
  );
}
