import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_images_bloc.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_images_event.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_my_images_bloc.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_my_images_event.dart';
import 'package:hollybike/event/bloc/event_map_images/event_map_images_bloc.dart';
import 'package:hollybike/event/bloc/event_map_images/event_map_images_event.dart';
import 'package:hollybike/event/bloc/event_map_images/event_map_images_state.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/widgets/images/event_image_picker_modal.dart';
import 'package:hollybike/image/bloc/image_list_state.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:material_ui/material_ui.dart';

import 'film_service.dart';

enum FilmImportResult { uploaded, cancelled, unavailable }

/// The film can open directly from home, outside the album's providers.
Future<FilmImportResult> importFilmPhotos(
  BuildContext context,
  FilmService service, {
  Future<List<File>> Function(ImageSource)? picker,
}) async {
  final participant = await service.participant();
  if (participant == null) return FilmImportResult.unavailable;
  if (!context.mounted || ModalRoute.isCurrentOf(context) != true) {
    return FilmImportResult.cancelled;
  }
  final events = context.read<EventRepository>();
  final images = service.photoImports(context.read<Downloader>());
  var result = FilmImportResult.cancelled;
  await showPhotoSheet<void>(
    context,
    builder: (_) => BlocProvider(
      create: (_) => EventMyImagesBloc(
        eventId: service.event,
        imageRepository: images,
        eventRepository: events,
      ),
      child: EventImagePickerModal(
        isImagesPublic: participant.isImagesPublic,
        picker: picker,
        readVisibility: () async {
          final current = await service.participant();
          if (current == null || current.userId != participant.userId) {
            result = FilmImportResult.unavailable;
            return null;
          }
          return current.isImagesPublic;
        },
        onUploaded: () => result = FilmImportResult.uploaded,
      ),
    ),
  );
  return result;
}

/// Only refresh views already loaded behind the film.
void refreshFilmAlbum(BuildContext context, int event) {
  final details = context.read<EventDetailsBloc?>();
  if (details == null || details.isClosed || details.eventId != event) return;
  details.add(LoadEventDetails());
  final album = context.read<EventImagesBloc?>();
  if (album != null &&
      !album.isClosed &&
      album.eventId == event &&
      album.state is! ImageListInitial) {
    album.add(RefreshEventImages());
  }
  final mine = context.read<EventMyImagesBloc?>();
  if (mine != null &&
      !mine.isClosed &&
      mine.eventId == event &&
      mine.state is! ImageListInitial) {
    mine.add(RefreshMyEventImages());
  }
  final map = context.read<EventMapImagesBloc?>();
  if (map != null &&
      !map.isClosed &&
      map.eventId == event &&
      map.state is EventMapImagesLoaded) {
    map.add(LoadEventMapImages());
  }
}
