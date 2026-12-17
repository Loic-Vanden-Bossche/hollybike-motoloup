/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/events_bloc/future_events_bloc.dart';
import 'package:hollybike/ui/widgets/buttons/glass_fab.dart';

import '../bloc/events_bloc/events_event.dart';
import '../bloc/events_bloc/events_state.dart';
import 'event_form/event_form_modal.dart';

class AddEventFloatingButton extends StatelessWidget {
  const AddEventFloatingButton({super.key});

  @override
  Widget build(BuildContext context) {
    return GlassFab(
      icon: Icons.add_rounded,
      label: 'Ajouter',
      onPressed: () async {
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
                final result = bloc.stream.firstWhere((s) => s is EventCreationSuccess || s is EventCreationFailure);
                bloc.add(CreateEvent(formData: formData));
                return await result is EventCreationSuccess;
              },
              submitButtonText: 'Créer',
            );
          },
        );
      },
    );
  }
}
