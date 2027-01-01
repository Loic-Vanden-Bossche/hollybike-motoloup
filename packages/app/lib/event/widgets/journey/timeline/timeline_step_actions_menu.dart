/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_bloc.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_event.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';

/// Use the visible ordinal when the step has no name. Its stored position
/// can differ after a removal or reordering.
String journeyStepLabel(EventJourneyStep step, int number) {
  final name = step.name?.trim();
  return name == null || name.isEmpty ? 'Étape $number' : name;
}

enum TimelineStepAction { rename, setCurrent, remove }

class TimelineStepActionsMenu extends StatelessWidget {
  final EventJourneyStep step;
  final EventDetails eventDetails;
  final String label;

  const TimelineStepActionsMenu({
    super.key,
    required this.step,
    required this.eventDetails,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GlassPopupMenuButton<TimelineStepAction>(
      padding: const EdgeInsets.all(10),
      tooltip: "Actions de l’étape",
      onSelected: (action) => _onAction(context, action),
      itemBuilder: (_) => [
        glassPopupMenuItem(
          value: TimelineStepAction.rename,
          label: 'Renommer',
          icon: Icons.edit_rounded,
        ),
        if (!step.isCurrent)
          glassPopupMenuItem(
            value: TimelineStepAction.setCurrent,
            label: 'Définir comme actuelle',
            icon: Icons.flag_rounded,
          ),
        glassPopupMenuItem(
          value: TimelineStepAction.remove,
          label: 'Retirer',
          icon: Icons.delete_rounded,
          color: scheme.error,
        ),
      ],
    );
  }

  Future<void> _onAction(
    BuildContext context,
    TimelineStepAction action,
  ) async {
    switch (action) {
      case TimelineStepAction.rename:
        final name = await showRideSheet<String>(
          context: context,
          builder: (_) => _StepNameForm(initialName: label),
        );
        if (name == null || name.isEmpty || !context.mounted) return;
        context.read<EventJourneyBloc>().add(
          RenameJourneyStepInEvent(
            eventId: eventDetails.event.id,
            stepId: step.id,
            name: name,
          ),
        );
        return;
      case TimelineStepAction.setCurrent:
        context.read<EventJourneyBloc>().add(
          SetCurrentJourneyStep(
            eventId: eventDetails.event.id,
            stepId: step.id,
          ),
        );
        return;
      case TimelineStepAction.remove:
        final confirmed = await showGlassConfirmationDialog(
          context: context,
          title: 'Retirer l’étape ?',
          message: '« $label » sera retirée de l’itinéraire de cette sortie.',
          confirmLabel: 'Retirer',
          destructiveConfirm: true,
        );
        if (confirmed != true || !context.mounted) return;
        context.read<EventJourneyBloc>().add(
          RemoveJourneyStepFromEvent(
            eventId: eventDetails.event.id,
            stepId: step.id,
          ),
        );
        return;
    }
  }
}

class _StepNameForm extends StatefulWidget {
  final String initialName;
  const _StepNameForm({required this.initialName});

  @override
  State<_StepNameForm> createState() => _StepNameFormState();
}

class _StepNameFormState extends State<_StepNameForm> {
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _confirm() {
    final name = _name.text.trim();
    if (name.isNotEmpty && ModalRoute.isCurrentOf(context) == true) {
      Navigator.pop(context, name);
    }
  }

  @override
  Widget build(BuildContext context) => RideSheetForm(
    title: 'Nom de l’étape',
    icon: Icons.route_outlined,
    footer: ValueListenableBuilder(
      valueListenable: _name,
      builder: (_, value, _) => FilledButton.icon(
        onPressed: value.text.trim().isEmpty ? null : _confirm,
        icon: const Icon(Icons.check_rounded),
        label: const Text('Valider'),
      ),
    ),
    children: [
      TextField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _confirm(),
        decoration: const InputDecoration(
          labelText: 'Nom',
          hintText: 'Ex. Col du Granier',
          prefixIcon: Icon(Icons.edit_outlined),
        ),
      ),
    ],
  );
}
