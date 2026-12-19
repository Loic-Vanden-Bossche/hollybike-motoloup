/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:hollybike/auth/types/auth_session.dart';

@immutable
abstract class MyPositionEvent {}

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
  DisableSendPositions();
}

class SubscribeToMyPositionUpdates extends MyPositionEvent {
  SubscribeToMyPositionUpdates();
}
