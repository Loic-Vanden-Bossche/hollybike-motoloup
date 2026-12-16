/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cupertino_ui/cupertino_ui.dart';

@immutable
abstract class UserJourneyDetailsEvent {}

class DeleteUserJourney extends UserJourneyDetailsEvent {
  DeleteUserJourney();
}

class DownloadUserJourney extends UserJourneyDetailsEvent {
  final String fileName;

  DownloadUserJourney({required this.fileName});
}
