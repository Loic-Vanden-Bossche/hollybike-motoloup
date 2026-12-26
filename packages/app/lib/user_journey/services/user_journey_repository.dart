/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/user_journey/services/user_journey_api.dart';

import '../debrief/ride_summary.dart';
import '../../shared/types/paginated_list.dart';
import '../type/journey_order.dart';
import '../type/user_journey.dart';

class UserJourneyRepository {
  final UserJourneyApi userJourneyApi;

  UserJourneyRepository({required this.userJourneyApi});

  Future<PaginatedList<UserJourney>> fetchUserJourneys(
    int page,
    int userJourneysPerPage,
    int userId, {
    String query = '',
    JourneyOrder order = JourneyOrder.newest,
  }) async {
    final pageResult = await userJourneyApi.getUserJourneys(
      page,
      userJourneysPerPage,
      userId,
      query: query,
      order: order,
    );

    return pageResult;
  }

  Future<PaginatedList<UserJourney>> refreshUserJourneys(
    int userJourneysPerPage,
    int userId, {
    String query = '',
    JourneyOrder order = JourneyOrder.newest,
  }) async {
    final pageResult = await userJourneyApi.getUserJourneys(
      0,
      userJourneysPerPage,
      userId,
      query: query,
      order: order,
    );

    return pageResult;
  }

  Future<List<RideSummary>> debrief(int id) => userJourneyApi.debrief(id);

  Future<void> downloadUserJourneyFile(int userJourneyId, String fileName) {
    return userJourneyApi.downloadUserJourneyFile(userJourneyId, fileName);
  }

  Future<void> deleteUserJourney(int userJourneyId) {
    return userJourneyApi.deleteUserJourney(userJourneyId);
  }
}
