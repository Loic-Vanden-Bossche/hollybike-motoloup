/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cupertino_ui/cupertino_ui.dart';

@immutable
abstract class ProfileJourneysEvent {}

class LoadProfileJourneysNextPage extends ProfileJourneysEvent {
  LoadProfileJourneysNextPage();
}

class RefreshProfileJourneys extends ProfileJourneysEvent {
  RefreshProfileJourneys();
}
