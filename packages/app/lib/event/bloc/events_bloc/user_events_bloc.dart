/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'events_bloc.dart';

class UserEventsBloc extends EventsBloc {
  UserEventsBloc({required super.eventRepository, super.userId})
    : super(requestType: "participating");
}
