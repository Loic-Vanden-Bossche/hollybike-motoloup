/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:hollybike/auth/types/auth_session.dart';

@immutable
sealed class MyPositionEvent {}

class EnableSendPosition extends MyPositionEvent {
  final int eventId;
  final String eventName;

  final Future<void> Function(SessionKey)? prepare;
  EnableSendPosition({
    required this.eventId,
    required this.eventName,
    this.prepare,
  });
}

class TrackingFailed extends MyPositionEvent {}

class DisableSendPositions extends MyPositionEvent {
  final int? eventId;
  final Completer<bool>? result;

  DisableSendPositions(int event, {this.result}) : eventId = event;
  DisableSendPositions.sessionEnded() : eventId = null, result = null;
}

class SubscribeToMyPositionUpdates extends MyPositionEvent {
  SubscribeToMyPositionUpdates();
}
