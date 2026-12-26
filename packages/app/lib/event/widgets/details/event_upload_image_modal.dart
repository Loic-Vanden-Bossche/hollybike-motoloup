/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:material_ui/material_ui.dart';

class EventUploadImageModal extends StatelessWidget {
  const EventUploadImageModal({super.key});

  @override
  Widget build(BuildContext context) => ImagePickerModal(
    purpose: PhotoPurpose.cover,
    onSubmit: (images) async {
      final bloc = context.read<EventDetailsBloc>();
      final upload = UploadEventImage(imageFile: images.single);
      bloc.add(upload);
      await upload.waitForUpload(bloc.stream);
    },
  );
}
