/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/types/minimal_event.dart';

enum EventStatus { loading, success, error, initial }

enum EventListFailure { refresh, more }

@immutable
class EventsState {
  final List<MinimalEvent> events;

  final EventStatus status;

  final EventListFailure? failure;
  final bool hasMore;
  final int nextPage;

  const EventsState({
    this.events = const [],
    this.failure,
    this.hasMore = true,
    this.nextPage = 0,
    this.status = EventStatus.initial,
  });

  EventsState copyWith({
    List<MinimalEvent>? events,
    bool? hasMore,
    int? nextPage,
    EventStatus? status,
  }) {
    return EventsState(
      events: events ?? this.events,
      failure: failure,
      hasMore: hasMore ?? this.hasMore,
      nextPage: nextPage ?? this.nextPage,
      status: status ?? this.status,
    );
  }
}

class EventInitial extends EventsState {}

class EventPageLoadInProgress extends EventsState {
  EventPageLoadInProgress(EventsState state)
    : super(
        events: state.events,
        hasMore: state.hasMore,
        nextPage: state.nextPage,
        status: EventStatus.loading,
      );
}

class EventPageLoadSuccess extends EventsState {
  EventPageLoadSuccess(EventsState state)
    : super(
        events: state.events,
        hasMore: state.hasMore,
        nextPage: state.nextPage,
        status: EventStatus.success,
      );
}

class EventPageLoadFailure extends EventsState {
  final String errorMessage;

  EventPageLoadFailure(
    EventsState state, {
    required this.errorMessage,
    required EventListFailure failure,
  }) : super(
         events: state.events,
         hasMore: state.hasMore,
         nextPage: state.nextPage,
         status: EventStatus.error,
         failure: failure,
       );
}

class EventCreationInProgress extends EventsState {
  EventCreationInProgress(EventsState state)
    : super(
        events: state.events,
        hasMore: state.hasMore,
        nextPage: state.nextPage,
        status: state.status,
        failure: state.failure,
      );
}

class EventCreationSuccess extends EventsState {
  final Event createdEvent;

  EventCreationSuccess(EventsState state, {required this.createdEvent})
    : super(
        events: state.events,
        hasMore: state.hasMore,
        nextPage: state.nextPage,
        status: state.status,
        failure: state.failure,
      );
}

class EventCreationFailure extends EventsState {
  final String errorMessage;

  EventCreationFailure(EventsState state, {required this.errorMessage})
    : super(
        events: state.events,
        hasMore: state.hasMore,
        nextPage: state.nextPage,
        status: state.status,
        failure: state.failure,
      );
}
