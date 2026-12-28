/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/auth/types/auth_session.dart';

import '../background/notif_facade.dart';
import '../permission.dart';

part 'notification_event.dart';
part 'notification_state.dart';

class NotificationBloc extends Bloc<NotificationEvent, NotificationState> {
  final RealtimeNotificationsFacade notifications;
  SessionKey? _activeSessionKey;
  StartNotificationService? _retryConnection;
  late final StreamSubscription<void> _permissions;

  NotificationBloc({required this.notifications})
    : super(NotificationInitial()) {
    _permissions = NotificationAccess.changes.listen((_) {
      if (!isClosed) add(_CheckPermission());
    });
    on<NotificationEvent>((event, emit) async {
      if (event is StartNotificationService) {
        await _onStartNotificationService(event, emit);
      } else if (event is StopNotificationService) {
        await _onStopNotificationService(event, emit);
      } else if (event is _CheckPermission && _retryConnection != null) {
        await _onStartNotificationService(_retryConnection!, emit);
      } else if (event is _CheckPermission && _activeSessionKey != null) {
        try {
          final started = await notifications.reconcilePermission();
          emit(
            started
                ? NotificationServiceRunning()
                : NotificationServiceStopped(),
          );
        } catch (_) {
          emit(NotificationServiceStopped());
        }
      }
    }, transformer: (events, mapper) => events.asyncExpand(mapper));
  }

  Future<void> _onStartNotificationService(
    StartNotificationService event,
    Emitter<NotificationState> emit,
  ) async {
    _retryConnection = null;
    final sessionKey = event.session.key;
    if (_activeSessionKey == sessionKey) {
      return;
    }

    try {
      if (_activeSessionKey != null) {
        await notifications.disconnect();
      }
      final started = await notifications.connectNotifications(event.session);
      _activeSessionKey = sessionKey;
      emit(
        started ? NotificationServiceRunning() : NotificationServiceStopped(),
      );
    } catch (_) {
      _retryConnection = event;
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
      _retryConnection = null;
      _activeSessionKey = null;
      emit(NotificationServiceStopped());
    }
  }

  @override
  Future<void> close() async {
    await _permissions.cancel();
    await super.close();
    try {
      // Disposing the UI engine must leave background pushes enabled.
      // Logout and account changes explicitly detach the phone above.
      await notifications.disconnect(signOut: false);
    } catch (_) {}
  }
}
