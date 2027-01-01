/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:developer';

import 'package:bloc/bloc.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/search/bloc/search_event.dart';
import 'package:hollybike/shared/types/paginated_list.dart';

import '../../event/types/minimal_event.dart';
import '../../profile/services/profile_repository.dart';
import '../../shared/utils/streams/stream_value.dart';
import 'search_state.dart';

class SearchBloc extends Bloc<SearchEvent, SearchState> {
  final EventRepository eventRepository;
  final ProfileRepository profileRepository;
  int _revision = 0;

  SearchBloc({required this.eventRepository, required this.profileRepository})
    : super(SearchInitial()) {
    on<SubscribeToEventsSearch>(_onSubscribeToEventsSearch);
    on<LoadEventsSearchNextPage>(_onLoadEventsSearchNextPage);
    on<LoadProfilesSearchNextPage>(_onLoadProfilesSearchNextPage);
    on<RefreshSearch>(_onRefreshSearch);
    on<ResetSearch>(_onResetSearch);
  }

  Future<void> _onSubscribeToEventsSearch(
    SubscribeToEventsSearch event,
    Emitter<SearchState> emit,
  ) async {
    await emit.forEach<StreamValue<List<MinimalEvent>, RefreshedType>>(
      eventRepository.searchEventsStream,
      onData: (data) {
        if (state.lastSearchQuery == null ||
            state.eventsNextPage == 0 ||
            state.eventsProgress == SearchProgress.loading) {
          return state;
        }
        final events = data.value;
        final isRefreshed = data.state;

        if (isRefreshed == RefreshedType.none) {
          return state.copyWith(events: events);
        }

        // A delayed events notification cannot confirm that profiles loaded.
        // Only the request that joined the two responses knows that.
        return state.copyWith(
          events: events,
          hasMoreEvents: isRefreshed == RefreshedType.refreshedAndHasMore,
          eventsNextPage: 1,
        );
      },
    );
  }

  Future<void> _onLoadEventsSearchNextPage(
    LoadEventsSearchNextPage event,
    Emitter<SearchState> emit,
  ) async {
    final query = state.lastSearchQuery;
    if (query == null ||
        state.refreshing ||
        !_canLoad(state.eventsProgress, state.hasMoreEvents, event.retry)) {
      return;
    }

    final revision = _revision;
    final next = state.eventsNextPage;
    emit(state.copyWith(eventsProgress: SearchProgress.loading));
    try {
      final page = next == 0
          ? await eventRepository.refreshEvents(null, query: query)
          : await eventRepository.fetchEvents(null, next, query: query);
      if (revision != _revision) return;
      emit(
        state.copyWith(
          events: [...state.events, ...page.items],
          eventsProgress: SearchProgress.ready,
          hasMoreEvents:
              page.refreshedType == RefreshedType.refreshedAndHasMore,
          eventsNextPage: next + 1,
        ),
      );
    } catch (e) {
      if (revision != _revision) return;
      log('Error while loading event matches', error: e);
      emit(state.copyWith(eventsProgress: SearchProgress.failed));
    }
  }

  Future<void> _onLoadProfilesSearchNextPage(
    LoadProfilesSearchNextPage event,
    Emitter<SearchState> emit,
  ) async {
    final query = state.lastSearchQuery;
    if (query == null ||
        state.refreshing ||
        !_canLoad(state.profilesProgress, state.hasMoreProfiles, event.retry)) {
      return;
    }

    final revision = _revision;
    final next = state.profilesNextPage;
    emit(state.copyWith(profilesProgress: SearchProgress.loading));
    try {
      final page = await profileRepository.searchProfiles(
        next == 0 ? null : next,
        eventRepository.numberOfEventsPerRequest,
        query,
      );
      if (revision != _revision) return;
      emit(
        state.copyWith(
          profiles: [...state.profiles, ...page.items],
          profilesProgress: SearchProgress.ready,
          hasMoreProfiles:
              page.refreshedType == RefreshedType.refreshedAndHasMore,
          profilesNextPage: next + 1,
        ),
      );
    } catch (e) {
      if (revision != _revision) return;
      log('Error while loading profile matches', error: e);
      emit(state.copyWith(profilesProgress: SearchProgress.failed));
    }
  }

  // Scrolling can only fetch a new page. A failed page waits for a deliberate retry.
  bool _canLoad(SearchProgress progress, bool hasMore, bool retry) => retry
      ? progress == SearchProgress.failed
      : hasMore && progress == SearchProgress.ready;

  Future<void> _onRefreshSearch(
    RefreshSearch event,
    Emitter<SearchState> emit,
  ) async {
    final revision = ++_revision;
    emit(SearchState(lastSearchQuery: event.query, refreshing: true));

    // A failing club endpoint must not hide matches from the other one.
    final (events, profiles) = await (
      _firstPage(() => eventRepository.refreshEvents(null, query: event.query)),
      _firstPage(
        () => profileRepository.searchProfiles(
          null,
          eventRepository.numberOfEventsPerRequest,
          event.query,
        ),
      ),
    ).wait;
    if (revision != _revision) return;

    final results = SearchState(
      lastSearchQuery: event.query,
      events: events?.items ?? const [],
      hasMoreEvents: events?.refreshedType == RefreshedType.refreshedAndHasMore,
      eventsNextPage: events == null ? 0 : 1,
      eventsProgress: events == null
          ? SearchProgress.failed
          : SearchProgress.ready,
      profiles: profiles?.items ?? const [],
      hasMoreProfiles:
          profiles?.refreshedType == RefreshedType.refreshedAndHasMore,
      profilesNextPage: profiles == null ? 0 : 1,
      profilesProgress: profiles == null
          ? SearchProgress.failed
          : SearchProgress.ready,
    );
    emit(results);
  }

  Future<PaginatedList<T>?> _firstPage<T>(
    Future<PaginatedList<T>> Function() load,
  ) async {
    try {
      return await load();
    } catch (e) {
      log('Error while searching for $T', error: e);
      return null;
    }
  }

  void _onResetSearch(ResetSearch event, Emitter<SearchState> emit) {
    _revision++;
    emit(SearchInitial());
  }
}
