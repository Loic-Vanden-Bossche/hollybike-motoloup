import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/offline/group_plan_store.dart';
import 'package:hollybike/offline/recording.dart' show recordingRoot;
import 'package:hollybike/positions/service/ride_sharing.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';

import 'ride_group.dart';

typedef BoardData = Map<String, dynamic>;
typedef BoardRequest = Future<OutingBoard> Function([BoardData? change]);
typedef BoardSave = Future<String?> Function(BoardData change);

class OutingBoard {
  final RideGroup group;
  final int? finish, originalFinish, sharingUntil;
  final bool muted;
  final List<BoardPost> posts;
  final Map<int, String> steps, stepActivities;
  final List<RollCall> stops;
  final List<RideIncident> incidents;
  final List<GroupPlan> plans;
  RollCall? get current => stops.where((s) => !s.closed).firstOrNull;

  OutingBoard.fromJson(BoardData data)
    : group = RideGroup.fromJson(data['group']),
      finish = data['finish'],
      originalFinish = data['originalFinish'],
      sharingUntil = data['sharingUntil'],
      muted = data['muted'],
      steps = {
        for (final s in data['steps'] ?? [])
          s['id'] as int: s['name'] as String,
      },
      stepActivities = {
        for (final s in data['steps'] ?? [])
          s['id'] as int: s['activity'] as String? ?? 'moto',
      },
      stops = [for (final s in data['stops'] ?? []) RollCall.fromJson(s)],
      plans = [for (final p in data['plans'] ?? []) GroupPlan.fromJson(p)],
      incidents = [
        for (final i in data['incidents'] ?? []) RideIncident.fromJson(i),
      ],
      posts = [for (final p in data['posts']) BoardPost.fromJson(p)];
}

class GroupPlan {
  final int step, version, extraMeters, extraSeconds, pauses;
  final String meeting, state, activity;
  final List<int> confirmed;

  bool get published => state == 'published';
  bool get withdrawn => state == 'withdrawn';

  GroupPlan.fromJson(BoardData data)
    : activity = data['activity'] ?? 'moto',
      step = data['step'],
      version = data['version'],
      extraMeters = data['extraMeters'] ?? 0,
      extraSeconds = data['extraSeconds'] ?? 0,
      pauses = data['pauses'] ?? 0,
      meeting = data['meeting'] ?? '',
      state = data['state'],
      confirmed = (data['confirmed'] as List? ?? []).cast<int>();

  BoardData change(String action) => {
    'action': action,
    'step': step,
    'version': version,
  };
}

class RideIncident {
  final int id, member, at, version;
  final String kind, text, pace, state;
  final int? helper, expires;
  final double? lat, lon;
  bool get closed => state == 'closed';

  RideIncident.fromJson(BoardData data)
    : id = data['id'],
      member = data['member'],
      at = data['at'],
      version = data['version'],
      kind = data['kind'],
      text = data['text'] ?? '',
      pace = data['pace'],
      state = data['state'],
      helper = data['helper'],
      expires = data['expires'],
      lat = (data['lat'] as num?)?.toDouble(),
      lon = (data['lon'] as num?)?.toDouble();
}

typedef RollMark = ({String state, int version});

class RollCall {
  final int id, at;
  final int? step;
  final String name;
  final bool closed;
  final Map<int, RollMark> marks;
  RollCall.fromJson(BoardData data)
    : id = data['id'],
      at = data['at'],
      step = data['step'],
      name = data['name'],
      closed = data['closed'],
      marks = {
        for (final m in data['marks'])
          m['member'] as int: (
            state: m['state'] as String,
            version: m['version'] as int,
          ),
      };

  bool canMark(RideGroup group, RideMember rider) {
    final me = group.me;
    if (!group.live || closed) return false;
    if (me.id == rider.id || me.organizer) return true;
    if (me.branch != null || rider.branch != null) {
      return me.branch == rider.branch &&
          (me.branchDuty == 'lead' || me.branchDuty == 'sweep');
    }
    return (me.duty == 'lead' || me.duty == 'sweep') && me.pace == rider.pace;
  }
}

class BoardPost {
  final int id, author, at, version;
  final String name, text;
  final String? pace;
  final int? branch;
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
      branch = p['branch'],
      announcement = p['announcement'],
      pinned = p['pinned'],
      required = p['required'],
      confirmed = (p['confirmed'] as List).cast<int>(),
      likes = (p['likes'] as List).cast<int>(),
      votes = (p['votes'] as List).cast<int>(),
      options = (p['options'] as List).cast<String>(),
      choice = p['choice'];

  bool concerns(RideMember rider) =>
      rider.id != author &&
      (branch == null || branch == rider.branch) &&
      (pace == null || pace == rider.pace);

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

  Future<GroupPlanStore> plans() async =>
      GroupPlanStore(await recordingRoot(session));

  Future<String> track(GroupPlan plan) async =>
      jsonEncode(await _request('/plan/${plan.step}/${plan.version}'));

  Future<BoardData> _request(String path, [BoardData? change]) async {
    Future<void> check() async {
      if (_cancel.isCancelled ||
          (await client.authPersistence?.currentSession)?.key != session) {
        throw GroupSessionChanged();
      }
    }

    await check();
    final response = await client.dio.request<BoardData>(
      '/events/$event/group/board$path',
      data: change,
      options: Options(
        method: change == null ? 'GET' : 'PATCH',
        extra: {AuthInterceptor.sessionKey: session},
        receiveTimeout: const Duration(seconds: 15),
      ),
      cancelToken: _cancel,
    );
    await check();
    return response.data!;
  }

  Future<void> _syncPlans(List<GroupPlan> current) async {
    try {
      await (await plans()).reconcile(event, current);
    } catch (_) {
      // An unavailable file system must not hide a successful group update.
    }
  }

  Future<OutingBoard> call([BoardData? change]) async {
    late final BoardData data;
    try {
      data = await _request('', change);
    } on DioException catch (e) {
      if (change == null && const {403, 404}.contains(e.response?.statusCode)) {
        await _syncPlans([]);
      }
      rethrow;
    }
    final board = OutingBoard.fromJson(data);
    if (board.group.self != self ||
        board.group.byId(self) == null ||
        !const {'Scheduled', 'Now'}.contains(board.group.phase)) {
      throw GroupSessionChanged();
    }
    if (board.finish != null &&
        board.originalFinish != null &&
        board.sharingUntil != null) {
      await RideSharing(session, event).observe(
        start: board.group.start,
        now: board.group.now,
        finish: board.finish!,
        originalFinish: board.originalFinish!,
        sharingUntil: board.sharingUntil!,
      );
    }
    if (data.containsKey('plans')) await _syncPlans(board.plans);
    return board;
  }
}
