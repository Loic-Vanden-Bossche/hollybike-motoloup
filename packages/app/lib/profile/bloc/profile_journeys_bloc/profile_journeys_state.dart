/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:hollybike/user_journey/type/journey_order.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

enum ProfileJourneysStatus { loading, success, error, initial }

@immutable
class ProfileJourneysState {
  final List<UserJourney> userJourneys;

  final bool hasMore;
  final int nextPage;
  final int? totalItems;
  final String query;
  final JourneyOrder order;

  final ProfileJourneysStatus status;
  bool get refreshFailed => false;

  const ProfileJourneysState({
    this.userJourneys = const [],
    this.hasMore = true,
    this.nextPage = 0,
    this.totalItems,
    this.query = '',
    this.order = JourneyOrder.newest,
    this.status = ProfileJourneysStatus.initial,
  });

  ProfileJourneysState.state(ProfileJourneysState state)
    : this(
        userJourneys: state.userJourneys,
        hasMore: state.hasMore,
        nextPage: state.nextPage,
        totalItems: state.totalItems,
        query: state.query,
        order: state.order,
        status: state.status,
      );

  ProfileJourneysState copyWith({
    ProfileJourneysStatus? status,
    List<UserJourney>? userJourneys,
    bool? hasMore,
    int? nextPage,
    int? totalItems,
    String? query,
    JourneyOrder? order,
  }) {
    return ProfileJourneysState(
      status: status ?? this.status,
      userJourneys: userJourneys ?? this.userJourneys,
      hasMore: hasMore ?? this.hasMore,
      nextPage: nextPage ?? this.nextPage,
      totalItems: totalItems ?? this.totalItems,
      query: query ?? this.query,
      order: order ?? this.order,
    );
  }
}

class ProfileJourneysInitial extends ProfileJourneysState {}

class ProfileJourneysPageLoadInProgress extends ProfileJourneysState {
  ProfileJourneysPageLoadInProgress(ProfileJourneysState state)
    : super.state(state.copyWith(status: ProfileJourneysStatus.loading));
}

class ProfileJourneysPageLoadSuccess extends ProfileJourneysState {
  ProfileJourneysPageLoadSuccess(ProfileJourneysState state)
    : super.state(state.copyWith(status: ProfileJourneysStatus.success));
}

class ProfileJourneysPageLoadFailure extends ProfileJourneysState {
  final String errorMessage;
  @override
  final bool refreshFailed;

  ProfileJourneysPageLoadFailure(
    ProfileJourneysState state, {
    required this.errorMessage,
    this.refreshFailed = false,
  }) : super.state(state.copyWith(status: ProfileJourneysStatus.error));
}
