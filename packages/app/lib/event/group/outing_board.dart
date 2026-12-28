import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';

import 'ride_group.dart';

typedef BoardData = Map<String, dynamic>;
typedef BoardRequest = Future<OutingBoard> Function([BoardData? change]);
typedef BoardSave = Future<String?> Function(BoardData change);

class OutingBoard {
  final RideGroup group;
  final bool muted;
  final List<BoardPost> posts;
  OutingBoard.fromJson(BoardData data)
    : group = RideGroup.fromJson(data['group']),
      muted = data['muted'],
      posts = [for (final p in data['posts']) BoardPost.fromJson(p)];
}

class BoardPost {
  final int id, author, at, version;
  final String name, text;
  final String? pace;
  final bool announcement, pinned, required;
  final List<int> confirmed, likes, votes;
  final List<String> options;
  final int? choice;

  BoardPost.fromJson(BoardData p)
    : id = p['id'],
      author = p['author'],
      at = p['at'],
      version = p['version'],
      name = p['name'],
      text = p['text'],
      pace = p['pace'],
      announcement = p['announcement'],
      pinned = p['pinned'],
      required = p['required'],
      confirmed = (p['confirmed'] as List).cast<int>(),
      likes = (p['likes'] as List).cast<int>(),
      votes = (p['votes'] as List).cast<int>(),
      options = (p['options'] as List).cast<String>(),
      choice = p['choice'];

  bool concerns(RideMember rider) =>
      rider.id != author && (pace == null || pace == rider.pace);

  BoardData change(String action) => {
    'action': action,
    'id': id,
    'version': version,
  };
}

class OutingBoardApi {
  final DioClient client;
  final SessionKey session;
  final int event, self;
  final _cancel = CancelToken();

  OutingBoardApi(this.client, this.session, this.event, this.self);
  void close() => _cancel.cancel();

  Future<OutingBoard> call([BoardData? change]) async {
    Future<void> check() async {
      if (_cancel.isCancelled ||
          (await client.authPersistence?.currentSession)?.key != session) {
        throw GroupSessionChanged();
      }
    }

    await check();
    final response = await client.dio.request<BoardData>(
      '/events/$event/group/board',
      data: change,
      options: Options(
        method: change == null ? 'GET' : 'PATCH',
        extra: {AuthInterceptor.sessionKey: session},
        receiveTimeout: const Duration(seconds: 15),
      ),
      cancelToken: _cancel,
    );
    await check();
    final board = OutingBoard.fromJson(response.data!);
    if (board.group.self != self ||
        board.group.byId(self) == null ||
        !const {'Scheduled', 'Now'}.contains(board.group.phase)) {
      throw GroupSessionChanged();
    }
    return board;
  }
}
