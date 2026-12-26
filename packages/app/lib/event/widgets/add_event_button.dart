/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/events_bloc/future_events_bloc.dart';
import 'package:hollybike/theme/holly_theme.dart';

import '../bloc/events_bloc/events_event.dart';
import '../bloc/events_bloc/events_state.dart';
import '../polls/poll_page.dart';
import 'event_form/event_form_modal.dart';

class AddEventButton extends StatelessWidget {
  const AddEventButton({super.key});

  @override
  Widget build(BuildContext context) {
    void create() {
      showModalBottomSheet<void>(
        isScrollControlled: true,
        context: context,
        enableDrag: false,
        isDismissible: false,
        backgroundColor: Colors.transparent,
        builder: (BuildContext modalContext) {
          return EventFormModal(
            onSubmit: (formData) async {
              final bloc = context.read<FutureEventsBloc>();
              final result = bloc.stream.firstWhere(
                (s) => s is EventCreationSuccess || s is EventCreationFailure,
              );
              bloc.add(CreateEvent(formData: formData));
              return await result is EventCreationSuccess;
            },
            submitButtonText: 'Enregistrer le brouillon',
            onPoll: (title, note) =>
                PollEntry.open(context, proposal: (title: title, note: note)),
          );
        },
      );
    }

    if (MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(390)) {
      final colors = Theme.of(context).colorScheme;
      return SizedBox.square(
        dimension: 48,
        child: IconButton.filled(
          tooltip: 'Créer une sortie',
          style: IconButton.styleFrom(
            backgroundColor: colors.copper,
            foregroundColor: colors.onCopper,
          ),
          onPressed: create,
          icon: const Icon(Icons.add_rounded),
        ),
      );
    }
    return FilledButton.icon(
      onPressed: create,
      icon: const Icon(Icons.add_rounded, size: 20),
      label: const Text('Créer une sortie'),
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
    );
  }
}
