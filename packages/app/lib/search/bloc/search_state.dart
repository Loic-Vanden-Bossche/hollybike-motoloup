/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:flutter/foundation.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/user/types/minimal_user.dart';

enum SearchStatus {
  fullLoading,
  loadingEvents,
  loadingProfiles,
  success,
  error,
  initial,
}

enum SearchProgress { ready, loading, failed }

@immutable
class SearchState {
  final String? lastSearchQuery;
  final bool refreshing;
  final List<MinimalEvent> events;
  final bool hasMoreEvents;
  final int eventsNextPage;
  final SearchProgress eventsProgress;
  final List<MinimalUser> profiles;
  final bool hasMoreProfiles;
  final int profilesNextPage;
  final SearchProgress profilesProgress;

  const SearchState({
    this.lastSearchQuery,
    this.refreshing = false,
    this.events = const [],
    this.hasMoreEvents = false,
    this.eventsNextPage = 0,
    this.eventsProgress = SearchProgress.ready,
    this.profiles = const [],
    this.hasMoreProfiles = false,
    this.profilesNextPage = 0,
    this.profilesProgress = SearchProgress.ready,
  });

  // One service returning a page cannot clear the other service's error.
  SearchStatus get status {
    if (lastSearchQuery == null) return SearchStatus.initial;
    if (refreshing) return SearchStatus.fullLoading;
    if (eventsProgress == SearchProgress.failed ||
        profilesProgress == SearchProgress.failed) {
      return SearchStatus.error;
    }
    if (eventsProgress == SearchProgress.loading) {
      return SearchStatus.loadingEvents;
    }
    if (profilesProgress == SearchProgress.loading) {
      return SearchStatus.loadingProfiles;
    }
    return SearchStatus.success;
  }

  SearchState copyWith({
    List<MinimalEvent>? events,
    List<MinimalUser>? profiles,
    bool? hasMoreEvents,
    int? eventsNextPage,
    SearchProgress? eventsProgress,
    bool? hasMoreProfiles,
    int? profilesNextPage,
    SearchProgress? profilesProgress,
  }) => SearchState(
    lastSearchQuery: lastSearchQuery,
    refreshing: refreshing,
    events: events ?? this.events,
    profiles: profiles ?? this.profiles,
    hasMoreEvents: hasMoreEvents ?? this.hasMoreEvents,
    eventsNextPage: eventsNextPage ?? this.eventsNextPage,
    eventsProgress: eventsProgress ?? this.eventsProgress,
    hasMoreProfiles: hasMoreProfiles ?? this.hasMoreProfiles,
    profilesNextPage: profilesNextPage ?? this.profilesNextPage,
    profilesProgress: profilesProgress ?? this.profilesProgress,
  );
}

class SearchInitial extends SearchState {}
