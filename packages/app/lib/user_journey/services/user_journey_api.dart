/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:dio/dio.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:hollybike/user_journey/type/journey_order.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

class UserJourneyApi {
  final DioClient client;
  final Downloader downloader;

  UserJourneyApi({required this.client, required this.downloader});

  Future<PaginatedList<UserJourney>> getUserJourneys(
    int page,
    int userJourneysPerPage,
    int userId, {
    String query = '',
    JourneyOrder order = JourneyOrder.newest,
  }) async {
    final session = (await client.authPersistence?.currentSession)?.key;
    final response = await client.dio.get(
      '/user-journeys/user/$userId',
      options: Options(extra: {AuthInterceptor.sessionKey: ?session}),
      queryParameters: {
        'page': page,
        'per_page': userJourneysPerPage,
        'sort': order.sort,
        if (query.trim().isNotEmpty) 'query': query.trim(),
      },
    );

    if (session != (await client.authPersistence?.currentSession)?.key) {
      throw StateError('Session modifiée');
    }
    return PaginatedList.fromJson(response.data, UserJourney.fromJson);
  }

  Future<List<RideSummary>> debrief(int id) async {
    final session = (await client.authPersistence?.currentSession)?.key;
    final result = await client.dio.get<List>(
      '/user-journeys/$id/debrief',
      options: Options(receiveTimeout: const Duration(seconds: 12)),
    );
    if (session != (await client.authPersistence?.currentSession)?.key) {
      throw StateError('Session modifiée');
    }
    final rows = result.data!.map((e) => RideSummary.read(e)).toList();
    if (rows.isEmpty || rows.first.id != id) {
      throw const FormatException('Trajet inconnu');
    }
    return rows;
  }

  Future<void> downloadUserJourneyFile(
    int userJourneyId,
    String fileName,
  ) async {
    await downloader.downloadFile(
      '/user-journeys/$userJourneyId/file',
      fileName,
      authenticate: true,
      extraHeaders: {'Accept': 'gpx'},
    );
  }

  Future<void> deleteUserJourney(int userJourneyId) async {
    await client.dio.delete('/user-journeys/$userJourneyId');
  }
}
