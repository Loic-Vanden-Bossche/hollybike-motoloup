/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cupertino_ui/cupertino_ui.dart';

@immutable
abstract class EventImagesEvent {}

class LoadEventImagesNextPage extends EventImagesEvent {
  LoadEventImagesNextPage();
}

class RefreshEventImages extends EventImagesEvent {
  RefreshEventImages();
}
