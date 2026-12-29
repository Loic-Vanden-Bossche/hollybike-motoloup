/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/events_bloc/future_events_bloc.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/club_finish.dart';

import '../bloc/events_bloc/events_event.dart';
import '../bloc/events_bloc/events_state.dart';
import '../polls/poll_page.dart';
import 'event_form/event_form_modal.dart';

class AddEventButton extends StatelessWidget {
  const AddEventButton({super.key, this.compact = false});

  final bool compact;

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
            onPoll: (proposal) => PollEntry.open(context, proposal: proposal),
          );
        },
      );
    }

    const description = 'Créer une sortie';
    final colors = Theme.of(context).colorScheme;
    final finish = Theme.of(context).extension<ClubFinish>();
    return Tooltip(
      message: description,
      excludeFromSemantics: true,
      child: FilledButton(
        onPressed: create,
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 44),
          fixedSize: const Size.fromHeight(44),
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 12),
          backgroundColor: colors.copper,
          foregroundColor: finish?.buttonInk ?? colors.onCopper,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: const StadiumBorder(),
          backgroundBuilder: (_, states, child) => finish == null
              ? child!
              : CopperFinish(
                  shape: const StadiumBorder(),
                  pressed: states.contains(WidgetState.pressed),
                  child: child,
                ),
        ),
        child: Semantics(
          label: description,
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              const Icon(Icons.add_rounded, size: 18),
              if (!compact) const Text('Créer'),
            ],
          ),
        ),
      ),
    );
  }
}
