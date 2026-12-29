import 'package:dio/dio.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:hollybike/shared/http/auth_interceptor.dart';

import 'coordination.dart';
import 'outing_board.dart';
import 'ride_group.dart';

class CoordinationApi {
  final OutingBoardApi board;
  final _cancel = CancelToken();
  CoordinationApi(this.board);

  String get key =>
      '${accountFolder(board.session)}.${board.self}.${board.event}';
  void close() {
    _cancel.cancel();
    board.close();
  }

  Future<void> check() async {
    if (_cancel.isCancelled ||
        (await board.client.authPersistence?.currentSession)?.key !=
            board.session) {
      throw GroupSessionChanged();
    }
  }

  Future<BoardData> _request(String path, [BoardData? change]) async {
    await check();
    final response = await board.client.dio.request<BoardData>(
      '/events/${board.event}/$path',
      data: change,
      options: Options(
        method: change == null ? 'GET' : 'PATCH',
        extra: {AuthInterceptor.sessionKey: board.session},
        receiveTimeout: const Duration(seconds: 15),
      ),
      cancelToken: _cancel,
    );
    await check();
    return response.data!;
  }

  Future<Coordination> read([BoardData? change]) async =>
      Coordination.fromJson(await _request('group/coordination', change));

  Future<GroupDay> call([BoardData? change]) async {
    final day = await read(change);
    // A meal volunteer needs only the aggregate. Never load the roster, board
    // or itineraries for this view, even when arriving via a direct link.
    return GroupDay(day, day.mealOnly ? null : await board.call());
  }

  Future<List<EventJourneyStep>> steps() async {
    final details = EventDetails.fromJson(await _request('details'));
    if (details.event.id != board.event ||
        details.callerParticipation?.userId != board.self) {
      throw GroupSessionChanged();
    }
    return details.journeySteps;
  }
}
