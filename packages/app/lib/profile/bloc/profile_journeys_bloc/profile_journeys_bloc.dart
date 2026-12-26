/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:bloc/bloc.dart';
import 'package:dio/dio.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_event.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_state.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

class ProfileJourneysBloc
    extends Bloc<ProfileJourneysEvent, ProfileJourneysState> {
  final int numberOfUserJourneysPerRequest = 10;

  final UserJourneyRepository userJourneyRepository;
  final int userId;

  ProfileJourneysBloc({
    required this.userJourneyRepository,
    required this.userId,
  }) : super(ProfileJourneysInitial()) {
    on<ProfileJourneysEvent>(_load);
  }

  Future<void> _load(
    ProfileJourneysEvent event,
    Emitter<ProfileJourneysState> emit,
  ) async {
    final refresh = event is! LoadProfileJourneysNextPage;
    var previous = state;
    if (event is ChangeProfileJourneyView) {
      final query = event.query.trim();
      if (query != previous.query || event.order != previous.order) {
        previous = ProfileJourneysState(query: query, order: event.order);
      }
    }
    if (!refresh &&
        (!previous.hasMore ||
            previous.refreshFailed ||
            previous.status == ProfileJourneysStatus.loading)) {
      return;
    }

    // A refresh supersedes any previous request, including an in-flight
    // append. Both its late result and its late error must be ignored.
    final pending = ProfileJourneysPageLoadInProgress(previous);
    emit(pending);
    final index = refresh ? 0 : previous.nextPage;
    try {
      final page = refresh
          ? await userJourneyRepository.refreshUserJourneys(
              numberOfUserJourneysPerRequest,
              userId,
              query: previous.query,
              order: previous.order,
            )
          : await userJourneyRepository.fetchUserJourneys(
              index,
              numberOfUserJourneysPerRequest,
              userId,
              query: previous.query,
              order: previous.order,
            );
      if (emit.isDone || !identical(state, pending)) return;

      // A new ride can shift a page boundary between two requests.
      final journeys = <int, UserJourney>{
        if (!refresh)
          for (final ride in previous.userJourneys) ride.id: ride,
        for (final ride in page.items) ride.id: ride,
      };
      emit(
        ProfileJourneysPageLoadSuccess(
          previous.copyWith(
            userJourneys: List.unmodifiable(journeys.values),
            totalItems: page.totalItems,
            hasMore:
                page.items.isNotEmpty &&
                index + 1 < page.totalPages &&
                journeys.length < page.totalItems,
            nextPage: index + 1,
          ),
        ),
      );
    } catch (error) {
      if (emit.isDone || !identical(state, pending)) return;
      final lostAccess =
          error is DioException &&
          const {401, 403, 404}.contains(error.response?.statusCode);
      emit(
        ProfileJourneysPageLoadFailure(
          lostAccess
              ? ProfileJourneysState(
                  hasMore: false,
                  query: previous.query,
                  order: previous.order,
                )
              : previous,
          refreshFailed: refresh || lostAccess,
          errorMessage: 'Trajets indisponibles',
        ),
      );
    }
  }
}

extension FirstWhenNotLoading on ProfileJourneysBloc {
  Future<ProfileJourneysState> get firstWhenNotLoading async {
    return stream.firstWhere(
      (state) => state is! ProfileJourneysPageLoadInProgress,
      orElse: () => state,
    );
  }
}
