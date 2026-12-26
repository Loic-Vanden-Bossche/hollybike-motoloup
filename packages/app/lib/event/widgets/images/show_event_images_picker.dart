/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_my_images_bloc.dart';
import 'package:hollybike/event/widgets/images/event_image_picker_modal.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';

void showEventImagesPicker(
  BuildContext context,
  int eventId, {
  EventMyImagesBloc? bloc,
  VoidCallback? onUploaded,
}) {
  final eventMyImagesBloc = bloc ?? context.read<EventMyImagesBloc>();
  final details = context.read<EventDetailsBloc>();
  final caller = details.state.eventDetails?.callerParticipation;
  if (eventMyImagesBloc.eventId != eventId || caller == null) return;
  showPhotoSheet<void>(
    context,
    builder: (_) => BlocProvider.value(
      value: eventMyImagesBloc,
      child: BlocSelector<EventDetailsBloc, EventDetailsState, bool?>(
        bloc: details,
        selector: (state) {
          final current = state.eventDetails;
          if (current == null || current.event.id != eventId) return null;
          final participation = current.callerParticipation;
          if (participation?.userId != caller.userId) return null;
          return participation?.isImagesPublic;
        },
        builder: (_, visibility) => EventImagePickerModal(
          isImagesPublic: visibility,
          onUploaded: onUploaded,
        ),
      ),
    ),
  );
}
