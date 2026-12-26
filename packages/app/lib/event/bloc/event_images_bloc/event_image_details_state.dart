import 'package:flutter/foundation.dart';
import 'package:hollybike/image/type/event_image_details.dart';

/// The sheet stays mounted across swipes. Each result belongs to the photo
/// that started the request, even if another photo is now on screen.
@immutable
sealed class EventImageDetailsState {
  const EventImageDetailsState(this.imageId);
  final int? imageId;
}

class EventImageDetailsInitial extends EventImageDetailsState {
  const EventImageDetailsInitial() : super(null);
}

class EventImageDetailsLoadInProgress extends EventImageDetailsState {
  const EventImageDetailsLoadInProgress(int super.imageId);
}

class EventImageDetailsLoadSuccess extends EventImageDetailsState {
  const EventImageDetailsLoadSuccess(int super.imageId, this.imageDetails);
  final EventImageDetails imageDetails;
}

class EventImageDetailsLoadFailure extends EventImageDetailsState {
  const EventImageDetailsLoadFailure(int super.imageId);
}

class DeleteImageSuccess extends EventImageDetailsState {
  const DeleteImageSuccess(int super.imageId);
}

class DownloadImageSuccess extends EventImageDetailsState {
  const DownloadImageSuccess(int super.imageId);
}

class ImageActionFailure extends EventImageDetailsState {
  const ImageActionFailure(int super.imageId, this.errorMessage);
  final String errorMessage;
}
