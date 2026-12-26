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
import 'package:hollybike/event/widgets/event_form/event_form.dart';
import 'package:hollybike/ui/widgets/modal/glass_bottom_modal.dart';

import 'event_discard_changes_dialog.dart';

class EventFormModal extends StatefulWidget {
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
  final void Function(String title, String note)? onPoll;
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
  State<EventFormModal> createState() => _EventFormModalState();
}

class _EventFormModalState extends State<EventFormModal> {
  bool touched = false;
  bool saving = false;

  Future<void> _submit(EventFormData data) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final success = await widget.onSubmit(data);
      if (!mounted) return;
      if (success) {
        Navigator.of(context).pop();
        return;
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  bool _discardDialogOpen = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          _handleClose();
        },
        child: GlassBottomModal(
          maxContentHeight: MediaQuery.sizeOf(context).height * .85,
          child: AbsorbPointer(
            absorbing: saving,
            child: EventForm(
              canEditDates: widget.canEditDates,
              enforceNoPastDates: widget.enforceNoPastDates,
              submitButtonText: saving
                  ? 'Enregistrement…'
                  : widget.submitButtonText,
              initialData: widget.initialData,
              onClose: _handleClose,
              onTouched: () {
                setState(() {
                  touched = true;
                });
              },
              onSubmit: _submit,
              onPoll: widget.onPoll,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleClose() async {
    if (saving) return;
    if (!touched) {
      Navigator.of(context).pop();
      return;
    }

    if (_discardDialogOpen) return;
    _discardDialogOpen = true;
    try {
      await showEventDiscardChangesDialog(context, () {
        Navigator.of(context).pop();
      });
    } finally {
      _discardDialogOpen = false;
    }
  }
}
