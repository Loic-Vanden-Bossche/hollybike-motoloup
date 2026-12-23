/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:bloc/bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/auth/types/auth_session.dart';

import '../background/notif_facade.dart';

part 'notification_event.dart';
part 'notification_state.dart';

class NotificationBloc extends Bloc<NotificationEvent, NotificationState> {
  final RealtimeNotificationsFacade notifications;
  SessionKey? _activeSessionKey;

  NotificationBloc({required this.notifications})
    : super(NotificationInitial()) {
    on<NotificationEvent>((event, emit) async {
      if (event is StartNotificationService) {
        await _onStartNotificationService(event, emit);
      } else if (event is StopNotificationService) {
        await _onStopNotificationService(event, emit);
      }
    }, transformer: (events, mapper) => events.asyncExpand(mapper));
  }

  Future<void> _onStartNotificationService(
    StartNotificationService event,
    Emitter<NotificationState> emit,
  ) async {
    final sessionKey = event.session.key;
    if (_activeSessionKey == sessionKey) {
      return;
    }

    try {
      if (_activeSessionKey != null) {
        await notifications.disconnect();
      }
      final started = await notifications.connectNotifications(event.session);
      _activeSessionKey = started ? sessionKey : null;
      emit(
        started ? NotificationServiceRunning() : NotificationServiceStopped(),
      );
    } catch (_) {
      _activeSessionKey = null;
      emit(NotificationServiceStopped());
    }
  }

  Future<void> _onStopNotificationService(
    StopNotificationService event,
    Emitter<NotificationState> emit,
  ) async {
    try {
      await notifications.disconnect();
    } catch (_) {
      // Best effort stop.
    } finally {
      _activeSessionKey = null;
      emit(NotificationServiceStopped());
    }
  }

  @override
  Future<void> close() async {
    await super.close();
    try {
      // Disposing the UI engine must leave background pushes enabled.
      // Logout and account changes explicitly detach the phone above.
      await notifications.disconnect(signOut: false);
    } catch (_) {}
  }
}
