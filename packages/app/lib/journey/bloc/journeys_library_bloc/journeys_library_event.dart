/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cupertino_ui/cupertino_ui.dart';

@immutable
abstract class JourneysLibraryEvent {}

class LoadJourneysLibraryNextPage extends JourneysLibraryEvent {
  LoadJourneysLibraryNextPage();
}

class RefreshJourneysLibrary extends JourneysLibraryEvent {
  RefreshJourneysLibrary();
}
