/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../auth/services/auth_persistence.dart';
import '../../background/background_location_facade.dart';
import 'my_position_event.dart';

class MyPositionBloc extends Bloc<MyPositionEvent, MyPositionState> {
  final EventRepository eventRepository;
  final BackgroundLocationFacade locationFacade;
  final AuthPersistence authPersistence;
  StreamSubscription<void>? _positionSubscription;
  int? _trackedEventId;

  int posCount = 0;

  MyPositionBloc({
    required this.eventRepository,
    required this.locationFacade,
    required this.authPersistence,
  }) : super(MyPositionInitial()) {
    // A delayed stop must never act on a different ride. Serialize starts,
    // service discovery and stops together, checking the owner at execution.
    on<MyPositionEvent>((event, emit) async {
      switch (event) {
        case SubscribeToMyPositionUpdates():
          await _onSubscribeToPositionUpdates(event, emit);
        case EnableSendPosition():
          await _onListenAndSendUserPosition(event, emit);
        case DisableSendPositions():
          await _onDisableSendPositions(event, emit);
        case TrackingFailed():
          _trackedEventId = null;
          emit(
            MyPositionFailure(
              state.copyWith(isRunning: false, status: MyPositionStatus.error),
              'GPS interrompu. Vérifiez le stockage et reprenez le trajet.',
            ),
          );
      }
    }, transformer: (events, mapper) => events.asyncExpand(mapper));
    locationFacade.onFailure = () => add(TrackingFailed());
  }

  /// True only when the requested recording has stopped and Android has
  /// acknowledged the final journal write.
  Future<bool> stopSharing(int eventId) {
    if (isClosed) return Future.value(false);
    final result = Completer<bool>();
    add(DisableSendPositions(eventId, result: result));
    return result.future;
  }

  Future<void> _onSubscribeToPositionUpdates(
    SubscribeToMyPositionUpdates event,
    Emitter<MyPositionState> emit,
  ) async {
    emit(MyPositionLoading(state));

    final prefs = await SharedPreferences.getInstance();
    final eventId = prefs.getInt('tracking_event_id');

    final isRunning = await locationFacade.backgroundService
        .isTrackingRunning();
    emit(
      MyPositionInitialized(
        MyPositionState(
          isRunning: isRunning,
          status: MyPositionStatus.success,
          eventId: isRunning ? eventId : null,
        ),
      ),
    );
    _trackedEventId = isRunning ? eventId : null;

    posCount = 0;

    await _positionSubscription?.cancel();
    _positionSubscription = locationFacade.backgroundService
        .getPositionStream()
        .listen((_) {
          posCount++;
          final trackedEventId = _trackedEventId;
          if (posCount >= 2 && trackedEventId != null) {
            eventRepository.onUserPositionSent(trackedEventId);
          }
        });
  }

  Future<void> _onListenAndSendUserPosition(
    EnableSendPosition event,
    Emitter<MyPositionState> emit,
  ) async {
    if (state.isRunning) return;
    emit(MyPositionLoading(state));

    try {
      final session = await authPersistence.currentSession;
      await locationFacade.start(
        event.eventId,
        session!,
        beforeStart: () async {
          await event.prepare?.call(session.key);
          if ((await authPersistence.currentSession)?.key != session.key) {
            throw StateError('Compte modifié');
          }
        },
      );
      _trackedEventId = event.eventId;
    } catch (e) {
      emit(
        MyPositionFailure(
          state.copyWith(
            isRunning: false,
            status: MyPositionStatus.error,
            eventId: event.eventId,
          ),
          "Impossible de démarrer le suivi de la position",
        ),
      );
      return;
    }

    final running = await locationFacade.backgroundService.isTrackingRunning();
    posCount = 0;

    emit(
      MyPositionStarted(
        state.copyWith(
          isRunning: running,
          status: running ? MyPositionStatus.success : MyPositionStatus.error,
          eventId: event.eventId,
        ),
      ),
    );
  }

  Future<void> _onDisableSendPositions(
    DisableSendPositions event,
    Emitter<MyPositionState> emit,
  ) async {
    if (event.eventId != null &&
        (!state.isRunning || state.eventId != event.eventId)) {
      event.result?.complete(false);
      return;
    }
    emit(MyPositionLoading(state));
    var saved = false;
    var running = state.isRunning;
    try {
      await locationFacade.stop();
      running = false;
      saved = true;
    } catch (_) {
      // A failed flush can still mean the radio is off. Never claim that
      // sharing stopped if the status itself could not be read.
      try {
        running = await locationFacade.backgroundService.isTrackingRunning();
      } catch (_) {
        // Keep the last known state.
      }
    }
    if (!running) {
      _trackedEventId = null;
      posCount = 0;
    }
    emit(
      saved
          ? MyPositionStopped(
              state.copyWith(
                isRunning: false,
                status: MyPositionStatus.success,
              ),
            )
          : MyPositionFailure(
              state.copyWith(
                isRunning: running,
                status: MyPositionStatus.error,
              ),
              running
                  ? 'Arrêt du partage non confirmé.'
                  : 'Partage arrêté. Sauvegarde GPS non confirmée.',
            ),
    );
    event.result?.complete(saved);
  }

  @override
  Future<void> close() async {
    await _positionSubscription?.cancel();
    locationFacade.onFailure = null;
    await locationFacade.dispose();
    return super.close();
  }
}
