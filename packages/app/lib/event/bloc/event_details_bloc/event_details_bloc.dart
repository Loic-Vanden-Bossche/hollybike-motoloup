/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:developer';

import 'package:bloc/bloc.dart';
import 'package:dio/dio.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/shared/utils/streams/stream_value.dart';

import '../../services/event/event_repository.dart';
import 'event_details_event.dart';
import 'event_details_state.dart';

class EventDetailsBloc extends Bloc<EventDetailsEvent, EventDetailsState> {
  final EventRepository _eventRepository;
  final EventParticipationRepository _eventParticipationRepository;
  final int eventId;

  EventDetailsBloc({
    required this._eventRepository,
    required this._eventParticipationRepository,
    required this.eventId,
  }) : super(const EventDetailsState()) {
    on<SubscribeToEvent>(_onSubscribeToEvent);
    on<LoadEventDetails>(_onLoadEventDetails);
    on<PublishEvent>(_onPublishEvent);
    on<JoinEvent>(_onJoinEvent);
    on<LeaveEvent>(_onLeaveEvent);
    on<EditEvent>(_onEditEvent);
    on<DeleteEvent>(_onDeleteEvent);
    on<CancelEvent>(_onCancelEvent);
    on<FinishEvent>(_onFinishEvent);
    on<TerminateUserJourney>(_onTerminateUserJourney);
    on<ResetUserJourney>(_onResetUserJourney);
    on<EventStarted>(_onEventStarted);
    on<UploadEventImage>(_onUploadEventImage);
  }

  Future<void> _onSubscribeToEvent(
    SubscribeToEvent event,
    Emitter<EventDetailsState> emit,
  ) async {
    await emit.forEach<StreamValue<EventDetails?, void>>(
      // A second screen for the same event can replay a stale membership.
      // Notification actions must wait for this route's own successful read.
      _eventRepository
          .eventDetailsStream(eventId)
          .where(
            (data) =>
                data.value != null &&
                !identical(data.value, state.eventDetails) &&
                (!event.waitForRefresh || state.eventDetails != null),
          ),
      onData: (data) =>
          EventDetailsState(eventDetails: data.value, status: state.status),
    );
  }

  Future<void> _onLoadEventDetails(
    LoadEventDetails event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(EventDetailsLoadInProgress(state));

    try {
      final details = await _eventRepository.fetchEventDetails(eventId);
      emit(EventDetailsLoadSuccess(state.copyWith(event: details)));
    } catch (e) {
      log('Error while loading event details', error: e);
      emit(
        EventDetailsLoadFailure(
          state,
          errorMessage: 'Impossible de charger les détails de la sortie',
        ),
      );
    }
  }

  Future<void> _onPublishEvent(
    PublishEvent event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(EventOperationInProgress(state));

    try {
      await _eventRepository.publishEvent(eventId);

      emit(EventOperationSuccess(state, successMessage: 'Sortie publiée'));
    } catch (e) {
      log('Error while publishing event', error: e);
      emit(
        EventOperationFailure(
          state,
          errorMessage: 'Impossible de publier la sortie',
        ),
      );
    }
  }

  Future<void> _onEditEvent(
    EditEvent event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(EventOperationInProgress(state));

    try {
      await _eventRepository.editEvent(
        eventId,
        event.formData.copyWith(
          startDate: event.formData.startDate.toUtc(),
          endDate: event.formData.endDate?.toUtc(),
        ),
      );

      emit(EventOperationSuccess(state, successMessage: 'Sortie modifiée'));
    } catch (e) {
      log('Error while editing event', error: e);
      emit(
        EventOperationFailure(
          state,
          errorMessage: 'Impossible de modifier la sortie',
        ),
      );
    }
  }

  Future<void> _onJoinEvent(
    JoinEvent event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(EventOperationInProgress(state));

    try {
      await _eventRepository.joinEvent(
        eventId,
        pilot: event.pilot,
        offer: event.offer,
      );

      emit(
        EventOperationSuccess(
          state,
          successMessage: 'Vous avez rejoint la sortie',
        ),
      );
    } catch (e) {
      final conflict = e is DioException && e.response?.statusCode == 409;
      emit(
        EventOperationFailure(
          state,
          errorMessage: conflict
              ? 'Cette place n’est plus disponible. Consultez les inscriptions.'
              : 'Impossible de rejoindre la sortie',
        ),
      );
    }
  }

  bool _leaving = false;
  bool get leaving => _leaving;

  Future<void> _onLeaveEvent(
    LeaveEvent event,
    Emitter<EventDetailsState> emit,
  ) async {
    if (_leaving) return;
    _leaving = true;
    emit(EventOperationInProgress(state));
    try {
      await _eventRepository.leaveEvent(eventId);
      emit(
        LeaveEventSuccess(
          state,
          successMessage: '${event.gpsStatus}Désinscription confirmée.',
        ),
      );
    } catch (_) {
      emit(
        LeaveEventFailure(
          state,
          errorMessage: '${event.gpsStatus}Désinscription non confirmée.',
        ),
      );
    } finally {
      _leaving = false;
    }
  }

  Future<void> _onDeleteEvent(
    DeleteEvent event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(DeleteEventInProgress(state));

    try {
      await _eventRepository.deleteEvent(eventId);

      emit(DeleteEventSuccess(state));
    } catch (e) {
      log('Error while deleting event', error: e);
      emit(
        DeleteEventFailure(
          state,
          errorMessage: 'Impossible de supprimer la sortie',
        ),
      );
    }
  }

  Future<void> _onCancelEvent(
    CancelEvent event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(EventOperationInProgress(state));

    try {
      await _eventRepository.cancelEvent(eventId);

      emit(EventOperationSuccess(state, successMessage: 'Sortie annulée'));
    } catch (e) {
      log('Error while canceling event', error: e);
      emit(
        EventOperationFailure(
          state,
          errorMessage: 'Impossible d\'annuler la sortie',
        ),
      );
    }
  }

  Future<void> _onFinishEvent(
    FinishEvent event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(EventOperationInProgress(state));

    try {
      await _eventRepository.finishEvent(eventId);

      emit(EventOperationSuccess(state, successMessage: 'Sortie terminée'));
    } catch (e) {
      log('Error while finishing event', error: e);
      emit(
        EventOperationFailure(
          state,
          errorMessage: 'Impossible de terminer la sortie',
        ),
      );
    }
  }

  Future<void> _onTerminateUserJourney(
    TerminateUserJourney event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(EventOperationInProgress(state));

    try {
      await _eventRepository.terminateUserJourney(
        eventId,
        stepId: event.stepId,
      );

      emit(EventOperationSuccess(state, successMessage: 'Trajet terminé'));
    } catch (e) {
      log('Error while terminating user journey', error: e);
      emit(
        EventOperationFailure(
          state,
          errorMessage: 'Impossible de terminer le trajet',
        ),
      );
    }
  }

  Future<void> _onResetUserJourney(
    ResetUserJourney event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(EventOperationInProgress(state));

    try {
      final resetJourney = await _eventRepository.resetUserJourney(
        eventId,
        stepId: event.stepId,
      );

      if (resetJourney == null) {
        log('User journey not initially set');
      } else {
        _eventParticipationRepository.onUserJourneyRemoved(resetJourney.id);
      }

      emit(UserJourneyReset(state));
    } catch (e) {
      log('Error while resetting user journey', error: e);
      emit(
        EventOperationFailure(
          state,
          errorMessage: 'Impossible de réinitialiser le trajet',
        ),
      );
    }
  }

  Future<void> _onEventStarted(
    EventStarted event,
    Emitter<EventDetailsState> emit,
  ) async {
    try {
      _eventRepository.eventStarted(eventId);
    } catch (e) {
      log('Error while starting event', error: e);
    }
  }

  Future<void> _onUploadEventImage(
    UploadEventImage event,
    Emitter<EventDetailsState> emit,
  ) async {
    emit(EventOperationInProgress(state));

    try {
      await _eventRepository.uploadEventImage(eventId, event.imageFile);

      emit(EventOperationSuccess(state, successMessage: 'Image mise à jour'));
      event.completeUpload(true);
    } catch (e) {
      event.completeUpload(false);
      log('Error while uploading event image', error: e);
      emit(
        EventOperationFailure(
          state,
          errorMessage: 'Impossible d\'ajouter l\'image',
        ),
      );
    }
  }
}

extension FirstWhenNotLoading on EventDetailsBloc {
  Future<EventDetailsState> get firstWhenNotLoading async {
    return stream.firstWhere(
      (s) => s is EventDetailsLoadSuccess || s is EventDetailsLoadFailure,
      orElse: () => state,
    );
  }
}
