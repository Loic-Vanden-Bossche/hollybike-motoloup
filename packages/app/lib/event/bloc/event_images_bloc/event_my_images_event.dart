/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:hollybike/event/bloc/photo_upload.dart';

@immutable
abstract class EventMyImagesEvent {}

class LoadMyEventImagesNextPage extends EventMyImagesEvent {
  LoadMyEventImagesNextPage();
}

class RefreshMyEventImages extends EventMyImagesEvent {
  RefreshMyEventImages();
}

class UploadEventImages extends EventMyImagesEvent with PhotoUpload {
  final List<File> images;

  final bool shareLocation;

  UploadEventImages({required this.images, required this.shareLocation});
}

class UpdateImagesVisibility extends EventMyImagesEvent with PhotoUpload {
  final bool isPublic;

  UpdateImagesVisibility({required this.isPublic});
}

class DeleteMyEventImages extends EventMyImagesEvent {
  final List<int> imageIds;

  DeleteMyEventImages({required this.imageIds});
}
