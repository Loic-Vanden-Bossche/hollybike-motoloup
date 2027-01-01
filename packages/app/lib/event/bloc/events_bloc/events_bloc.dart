/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:developer';

import 'package:bloc/bloc.dart';
import 'package:dio/dio.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/shared/utils/streams/stream_value.dart';

import '../../services/event/event_repository.dart';
import 'events_event.dart';
import 'events_state.dart';

abstract class EventsBloc extends Bloc<EventsEvent, EventsState> {
  final EventRepository eventRepository;
  final String requestType;
  final int? userId;

  EventsBloc({
    required this.eventRepository,
    required this.requestType,
    this.userId,
  }) : super(EventInitial()) {
    on<SubscribeToEvents>(onSubscribeToEvents);
    on<LoadEventsNextPage>(onLoadEventsNextPage);
    on<RefreshEvents>(_onRefreshEvents);
  }

  Stream<StreamValue<List<MinimalEvent>, RefreshedType>> _getStream() {
    if (requestType == "participating") {
      return eventRepository.userEventsStream(
        userId ?? EventRepository.participatingStreamKey,
      );
    }
    if (requestType == "future") {
      return eventRepository.futureStream;
    } else {
      return eventRepository.archivedEventsStream;
    }
  }

  Future<void> onSubscribeToEvents(
    SubscribeToEvents event,
    Emitter<EventsState> emit,
  ) async {
    await emit.forEach<StreamValue<List<MinimalEvent>, RefreshedType>>(
      // Each list refreshes on mount. Ignore the shared stream's replay:
      // it may belong to a profile or account that just closed.
      _getStream().skip(1),
      onData: (data) {
        final events = data.value;
        final isRefreshed = data.state;

        if (isRefreshed == RefreshedType.none) {
          return state.copyWith(events: events);
        }

        return EventPageLoadSuccess(
          state.copyWith(
            events: events,
            hasMore: isRefreshed == RefreshedType.refreshedAndHasMore,
            nextPage: 1,
          ),
        );
      },
    );
  }

  Future<void> onLoadEventsNextPage(
    LoadEventsNextPage event,
    Emitter<EventsState> emit,
  ) async {
    if (state.hasMore == false || state.status == EventStatus.loading) {
      return;
    }

    emit(EventPageLoadInProgress(state));

    try {
      PaginatedList<MinimalEvent> page = await eventRepository.fetchEvents(
        requestType,
        state.nextPage,
        userId: userId,
      );

      emit(
        EventPageLoadSuccess(
          state.copyWith(
            hasMore: page.refreshedType == RefreshedType.refreshedAndHasMore,
            nextPage: state.nextPage + 1,
          ),
        ),
      );
    } catch (e) {
      emit(_failure(e, EventListFailure.more));
    }
  }

  Future<void> _onRefreshEvents(
    RefreshEvents event,
    Emitter<EventsState> emit,
  ) async {
    if (state.status == EventStatus.loading) return;
    emit(EventPageLoadInProgress(state));

    try {
      await eventRepository.refreshEvents(requestType, userId: userId);
    } catch (e) {
      emit(_failure(e, EventListFailure.refresh));
    }
  }

  EventsState _failure(Object e, EventListFailure failure) {
    log('Event list request failed: ${failure.name}', error: e);
    // Keep the viewport and cursor on a transient error. A revoked
    // permission or a changed account must not leave the old list visible.
    final restricted =
        e is DioException &&
        (e.type == DioExceptionType.cancel ||
            const {401, 403, 404}.contains(e.response?.statusCode));
    return EventPageLoadFailure(
      restricted ? EventInitial() : state,
      failure: failure,
      errorMessage: 'Une erreur est survenue.',
    );
  }
}

extension FirstWhenNotLoading on EventsBloc {
  Future<EventsState> get firstWhenNotLoading async {
    return stream.firstWhere(
      (state) => state.status != EventStatus.loading,
      orElse: () => state,
    );
  }
}
