/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loic Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/event/widgets/event_form/event_form.dart';
import 'package:hollybike/ui/widgets/modal/glass_bottom_modal.dart';

import 'event_discard_changes_dialog.dart';

class EventFormModal extends StatefulWidget {
  final Future<bool> Function(EventFormData) onSubmit;
  final String submitButtonText;
  final EventFormData? initialData;
  final bool canEditDates;
  final bool enforceNoPastDates;

  const EventFormModal({
    super.key,
    required this.onSubmit,
    required this.submitButtonText,
    this.initialData,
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
