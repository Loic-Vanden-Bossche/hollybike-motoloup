/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:hollybike/user_journey/type/journey_order.dart';

@immutable
abstract class ProfileJourneysEvent {}

class LoadProfileJourneysNextPage extends ProfileJourneysEvent {
  LoadProfileJourneysNextPage();
}

class RefreshProfileJourneys extends ProfileJourneysEvent {
  RefreshProfileJourneys();
}

class ChangeProfileJourneyView extends ProfileJourneysEvent {
  final String query;
  final JourneyOrder order;

  ChangeProfileJourneyView({required this.query, required this.order});
}
