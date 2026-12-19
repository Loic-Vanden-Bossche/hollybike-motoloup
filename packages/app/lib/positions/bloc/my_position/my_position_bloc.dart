/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:bloc/bloc.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../auth/services/auth_persistence.dart';
import '../../background/background_location_facade.dart';
import 'my_position_event.dart';

import 'dart:async';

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
    on<SubscribeToMyPositionUpdates>(_onSubscribeToPositionUpdates);
    on<EnableSendPosition>(_onListenAndSendUserPosition);
    on<DisableSendPositions>(_onDisableSendPositions);
    locationFacade.onFailure = () => add(TrackingFailed());
    on<TrackingFailed>((event, emit) {
      _trackedEventId = null;
      emit(
        MyPositionFailure(
          state.copyWith(isRunning: false, status: MyPositionStatus.error),
          'GPS interrompu. Vérifiez le stockage et reprenez le trajet.',
        ),
      );
    });
  }

  Future<void> _onSubscribeToPositionUpdates(
    SubscribeToMyPositionUpdates event,
    Emitter<MyPositionState> emit,
  ) async {
    emit(MyPositionLoading(state));

    final prefs = await SharedPreferences.getInstance();
    final eventId = prefs.getInt('tracking_event_id');

    emit(
      MyPositionInitialized(state.copyWith(isRunning: false, eventId: null)),
    );

    final isRunning = await locationFacade.backgroundService
        .isTrackingRunning();

    emit(
      MyPositionInitialized(
        state.copyWith(
          isRunning: isRunning,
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
    emit(MyPositionLoading(state));

    if (state.isRunning) {
      await locationFacade.stop();
    }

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
    emit(MyPositionLoading(state));

    await locationFacade.stop();
    _trackedEventId = null;

    final running = await locationFacade.backgroundService.isTrackingRunning();
    posCount = 0;

    emit(
      MyPositionStopped(
        state.copyWith(
          isRunning: running,
          status: running ? MyPositionStatus.error : MyPositionStatus.success,
        ),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _positionSubscription?.cancel();
    locationFacade.onFailure = null;
    await locationFacade.dispose();
    return super.close();
  }
}
