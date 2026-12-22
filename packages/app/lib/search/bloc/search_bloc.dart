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
  bool _loadingEvents = false;
  bool _loadingProfiles = false;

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
            state.status == SearchStatus.fullLoading) {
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
    if (state.hasMoreEvents == false ||
        _loadingEvents ||
        state.status == SearchStatus.fullLoading ||
        state.lastSearchQuery == null) {
      return;
    }

    final revision = _revision;
    _loadingEvents = true;
    emit(SearchLoadInProgress(state, SearchStatus.loadingEvents));

    try {
      final page = await eventRepository.fetchEvents(
        null,
        state.eventsNextPage,
        query: state.lastSearchQuery as String,
      );
      if (revision != _revision) return;

      emit(
        SearchLoadSuccess(
          state.copyWith(
            hasMoreEvents:
                page.refreshedType == RefreshedType.refreshedAndHasMore,
            eventsNextPage: state.eventsNextPage + 1,
          ),
        ),
      );
    } catch (e) {
      if (revision == _revision) {
        emit(handleError(e, 'Error while loading next page of events'));
      }
    } finally {
      if (revision == _revision) _loadingEvents = false;
    }
  }

  Future<void> _onLoadProfilesSearchNextPage(
    LoadProfilesSearchNextPage event,
    Emitter<SearchState> emit,
  ) async {
    if (state.hasMoreProfiles == false ||
        _loadingProfiles ||
        state.status == SearchStatus.fullLoading ||
        state.lastSearchQuery == null) {
      return;
    }

    final revision = _revision;
    _loadingProfiles = true;
    emit(SearchLoadInProgress(state, SearchStatus.loadingProfiles));

    try {
      final page = await profileRepository.searchProfiles(
        state.profilesNextPage,
        eventRepository.numberOfEventsPerRequest,
        state.lastSearchQuery as String,
      );
      if (revision != _revision) return;

      emit(
        SearchLoadSuccess(
          state.copyWith(
            profiles: state.profiles + page.items,
            hasMoreProfiles:
                page.refreshedType == RefreshedType.refreshedAndHasMore,
            profilesNextPage: state.profilesNextPage + 1,
          ),
        ),
      );
    } catch (e) {
      if (revision == _revision) {
        emit(handleError(e, 'Error while loading next page of profiles'));
      }
    } finally {
      if (revision == _revision) _loadingProfiles = false;
    }
  }

  Future<void> _onRefreshSearch(
    RefreshSearch event,
    Emitter<SearchState> emit,
  ) async {
    final revision = ++_revision;
    _loadingEvents = _loadingProfiles = false;
    emit(
      SearchLoadInProgress(
        SearchState(lastSearchQuery: event.query),
        SearchStatus.fullLoading,
      ),
    );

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
      eventsNextPage: 1,
      profiles: profiles?.items ?? const [],
      hasMoreProfiles:
          profiles?.refreshedType == RefreshedType.refreshedAndHasMore,
      profilesNextPage: 1,
    );
    emit(
      events == null || profiles == null
          ? SearchLoadFailure(results, errorMessage: 'Recherche incomplète.')
          : SearchLoadSuccess(results),
    );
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
    _loadingEvents = _loadingProfiles = false;
    emit(SearchInitial());
  }

  SearchState handleError(Object e, String logMessage) {
    log(logMessage, error: e);
    return SearchLoadFailure(state, errorMessage: 'Une erreur est survenue.');
  }
}
