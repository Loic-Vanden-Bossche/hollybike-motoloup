/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:developer';

import 'package:bloc/bloc.dart';
import 'package:hollybike/image/bloc/image_list_bloc.dart';
import 'package:hollybike/image/bloc/image_list_state.dart';
import 'package:hollybike/image/services/image_repository.dart';

import '../../../image/type/event_image.dart';
import '../../../shared/types/paginated_list.dart';
import '../../services/event/event_repository.dart';
import 'event_my_images_event.dart';

class EventMyImagesBloc extends ImageListBloc<EventMyImagesEvent> {
  final int numberOfImagesPerRequest = 20;

  final int eventId;

  final ImageRepository imageRepository;
  final EventRepository eventRepository;

  EventMyImagesBloc({
    required this.eventId,
    required this.imageRepository,
    required this.eventRepository,
  }) : super(ImageListInitial()) {
    on<LoadMyEventImagesNextPage>(_onLoadMyEventImagesNextPage);
    on<RefreshMyEventImages>(_onRefreshMyEventImages);
    on<UploadEventImages>(_onUploadEventImages);
    on<UpdateImagesVisibility>(_onUpdateImagesVisibility);
    on<DeleteMyEventImages>(_onDeleteMyEventImages);
  }

  Future<void> _onLoadMyEventImagesNextPage(
    LoadMyEventImagesNextPage event,
    Emitter<ImageListState> emit,
  ) async {
    if (state.hasMore == false || state.status == EventImagesStatus.loading) {
      return;
    }

    emit(ImageListPageLoadInProgress(state));

    try {
      PaginatedList<EventImage> page = await imageRepository.fetchMyEventImages(
        eventId,
        state.nextPage,
        numberOfImagesPerRequest,
      );

      emit(
        ImageListPageLoadSuccess(
          state.copyWith(
            images: [...state.images, ...page.items],
            hasMore: page.items.length == numberOfImagesPerRequest,
            nextPage: state.nextPage + 1,
          ),
        ),
      );
    } catch (e) {
      log('Error while loading next page of images', error: e);
      emit(
        ImageListPageLoadFailure(
          state.copyWith(hasMore: false),
          errorMessage: 'Une erreur est survenue.',
        ),
      );
      return;
    }
  }

  Future<void> _onRefreshMyEventImages(
    RefreshMyEventImages event,
    Emitter<ImageListState> emit,
  ) async {
    emit(ImageListPageLoadInProgress(state));

    try {
      PaginatedList<EventImage> page = await imageRepository
          .refreshMyEventImages(eventId, numberOfImagesPerRequest);

      emit(
        ImageListPageLoadSuccess(
          state.copyWith(
            images: page.items,
            hasMore: page.items.length == numberOfImagesPerRequest,
            nextPage: 1,
          ),
        ),
      );
    } catch (e) {
      log('Error while refreshing images', error: e);
      emit(
        ImageListPageLoadFailure(
          state.copyWith(hasMore: false),
          errorMessage: 'Une erreur est survenue.',
        ),
      );
      return;
    }
  }

  Future<void> _onUploadEventImages(
    UploadEventImages event,
    Emitter<ImageListState> emit,
  ) async {
    emit(ImageListOperationInProgress(state));

    try {
      await imageRepository.uploadEventImages(
        eventId,
        event.images,
        shareLocation: event.shareLocation,
      );

      emit(
        ImageListOperationSuccess(
          state,
          shouldRefresh: true,
          successMessage: "Photos ajoutées avec succès",
        ),
      );
      event.completeUpload(true);
    } catch (e) {
      event.completeUpload(false);
      log('Error while uploading images', error: e);
      emit(
        ImageListOperationFailure(
          state,
          errorMessage: 'Une erreur est survenue.',
        ),
      );
      return;
    }
  }

  // A timed-out PATCH may still have reached the server. Confirm the
  // audience again before the next upload, even if the choice was reverted.
  bool _visibilityUnconfirmed = false;

  Future<void> saveVisibility(bool isPublic, {bool? current}) {
    if (!_visibilityUnconfirmed && current == isPublic) {
      return Future.value();
    }
    final update = UpdateImagesVisibility(isPublic: isPublic);
    add(update);
    return update.waitForUpload(stream);
  }

  Future<void> _onUpdateImagesVisibility(
    UpdateImagesVisibility event,
    Emitter<ImageListState> emit,
  ) async {
    emit(ImageListOperationInProgress(state));

    try {
      _visibilityUnconfirmed = true;
      await imageRepository.updateImagesVisibility(eventId, event.isPublic);

      eventRepository.onImagesVisibilityUpdated(event.isPublic, eventId);

      _visibilityUnconfirmed = false;
      emit(ImageListOperationSuccess(state));
      event.completeUpload(true);
    } catch (e) {
      event.completeUpload(false);
      log('Error while updating images visibility', error: e);
      emit(
        ImageListOperationFailure(
          state,
          errorMessage: 'Visibilité non confirmée. Réessayez.',
        ),
      );
      return;
    }
  }

  Future<void> _onDeleteMyEventImages(
    DeleteMyEventImages event,
    Emitter<ImageListState> emit,
  ) async {
    emit(ImageListOperationInProgress(state));

    try {
      await imageRepository.deleteImages(event.imageIds);

      final updatedImages = state.images
          .where((img) => !event.imageIds.contains(img.id))
          .toList();

      final count = event.imageIds.length;
      emit(
        ImageListOperationSuccess(
          state.copyWith(images: updatedImages),
          successMessage: count == 1
              ? 'Photo supprimée'
              : '$count photos supprimées',
        ),
      );
    } catch (e) {
      log('Error while deleting images', error: e);
      emit(
        ImageListOperationFailure(
          state,
          errorMessage: 'Une erreur est survenue.',
        ),
      );
    }
  }
}

extension FirstWhenNotLoading on EventMyImagesBloc {
  Future<ImageListState> get firstWhenNotLoading async {
    return stream.firstWhere((state) {
      return state is! ImageListPageLoadInProgress;
    });
  }
}
