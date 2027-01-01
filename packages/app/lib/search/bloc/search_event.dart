/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';

@immutable
abstract class SearchEvent {}

class SubscribeToEventsSearch extends SearchEvent {
  SubscribeToEventsSearch();
}

class LoadEventsSearchNextPage extends SearchEvent {
  final bool retry;
  LoadEventsSearchNextPage({this.retry = false});
}

class LoadProfilesSearchNextPage extends SearchEvent {
  final bool retry;
  LoadProfilesSearchNextPage({this.retry = false});
}

class RefreshSearch extends SearchEvent {
  final String query;

  RefreshSearch({required this.query});
}

class ResetSearch extends SearchEvent {
  ResetSearch();
}
