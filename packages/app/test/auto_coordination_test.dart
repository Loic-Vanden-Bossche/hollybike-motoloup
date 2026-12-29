import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auto/auto_coordination.dart';
import 'package:hollybike/event/group/briefing_audio.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/crew_tracker.dart';

import 'crew_watch_test.dart' show fix, time;

import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:hollybike/shared/http/dio_client.dart';

import 'outing_board_test.dart' show boardData;

class _Login extends Fake implements AuthPersistence {
  final session = AuthSession(
    token: 'test',
    refreshToken: 'test',
    deviceId: 'phone',
    email: 'lou@example.invalid',
    host: 'https://test.invalid',
  );
  @override
  Future<AuthSession?> get currentSession async => session;
  @override
  Future<AuthSession?> find(SessionKey key) async =>
      key == session.key ? session : null;
  @override
  Future<AuthSession> fresh(AuthSession session) async => session;
}

class _Roster extends RideGroupApi {
  @override
  final SessionKey session;
  _Roster(DioClient client, this.session) : super(client, 8);
}

class _Crew extends Fake implements CrewWatch {
  @override
  final RideGroupApi api;
  _Crew(this.api);
  @override
  int get self => 1;
  @override
  bool get available => true;
  @override
  bool get guiding => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const first = Location(6, 45);
  const points = [
    [6, 45, 0],
    [6.02, 45, 1600],
  ];
  GuideSession guide() =>
      GuideSession(GuideRoute.read({'points': points}))
        ..accept(const GuideFix(first, 2000, 3, 0, 0), 2000);

  test(
    'Deux départs de même allure ne mélangent pas leurs positions et rôles',
    () {
      final raw = boardData();
      final group = raw['group'] as Map;
      group['phase'] = 'Now';
      final rows = group['members'];
      rows[0]['branch'] = 4;
      rows[0]['branchDuty'] = 'rider';
      rows[1]['branch'] = 4;
      rows[1]['branchDuty'] = 'lead';
      rows[2]['branch'] = 5;
      final roster = RideGroup.fromJson(Map<String, dynamic>.from(group));
      final tracker = CrewTracker();
      for (final id in [2, 3]) {
        tracker.accept(fix(id, 10), time(10));
      }
      expect(tracker.positions(roster, time(10)).map((p) => p.member.id), [2]);
      expect(tracker.report(roster, time(10)).marshal, isFalse);
      expect(roster.byId(2)!.ridingDuty, 'lead');
    },
  );
  test('Le plan B nécessite un arrêt réel et un tracé moto', () {
    final ride = guide();
    final route = ride.original;
    expect(
      ride.followPlan(
        GuideRoute.read({'points': points, 'activity': 'road'}),
        4,
        2000,
      ),
      isFalse,
    );
    expect(ride.followPlan(route, 4, 15000), isFalse);
    ride.accept(const GuideFix(first, 3000, 3, 7, 0), 3000);
    expect(ride.followPlan(route, 4, 3000), isFalse);
    expect(ride.original, same(route));
    expect(ride.planVersion, isNull);
  });
  test('Une republication pendant le téléchargement exige un nouvel accord et le téléphone retrouve le bon tracé', () async {
    final auth = _Login();
    final key = auth.session.key;
    final client = DioClient(authPersistence: auth);
    final crew = _Crew(_Roster(client, key));
    final day = AutoCoordination();
    addTearDown(() {
      day.close();
      client.dio.close(force: true);
    });
    final ride = guide();
    final messages = <Map<String, Object>>[];
    final decisions = <int>[];
    int version = 4;
    bool accepted = false, stopped = true;
    int downloads = 0;
    client.addInterceptor(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final data = <String, dynamic>{};
          if (request.path.endsWith('/coordination')) {
            data.addAll({
              'version': 2,
              'updated': 100,
              'briefing': 'Pause au lac',
            });
          } else if (request.path.endsWith('/board')) {
            if (request.method == 'PATCH') {
              decisions.add(request.data['version']);
              accepted = true;
            }
            data.addAll(boardData(empty: true));
            data['group']['phase'] = 'Now';
            data['plans'] = [
              {
                'version': version,
                'state': 'published',
                'step': 12,
                'extraSeconds': 720,
                'extraMeters': 3500,
                'meeting': 'Pont du Lac',
                'confirmed': [if (accepted) 1],
              },
            ];
          } else if (request.path.endsWith('/plan/12/$version')) {
            downloads++;
            data['points'] = [
              [6, 45, 0],
              [6, 45.02, 2200],
            ];
            if (version == 4) {
              version = 5;
              accepted = false;
            }
          } else {
            fail(request.path);
          }
          handler.resolve(
            Response<Map<String, dynamic>>(requestOptions: request, data: data),
          );
        },
      ),
    );
    Future<void> run(String action) => day.run(
      action,
      crew: crew,
      identity: {
        'network': true,
        'event': 8,
        'step': 12,
        'account': accountFolder(key),
      },
      guide: ride,
      stopped: () => stopped,
      send: messages.add,
      launch: (route, v) => ride.followPlan(route, v, 2000),
    );
    await run('autoDay');
    expect(messages.last['difference'], contains('+12 min'));
    await run('autoDayGuide:4');
    expect(downloads, 0);
    await run('autoDayConfirm:4');
    expect(decisions, [4]);
    expect(ride.planVersion, isNull);
    await run('autoDayGuide:4');
    expect(messages.last['version'], 5);
    expect(messages.last['confirmed'], false);
    expect(ride.planVersion, isNull);
    await run('autoDayConfirm:4');
    stopped = false;
    await run('autoDayConfirm:5');
    expect(decisions, [4]);
    stopped = true;
    await run('autoDayConfirm:5');
    await run('autoDayGuide:5');
    expect(decisions, [4, 5]);
    expect(messages.last['launched'], true);
    final data = GuideTransfer().save(ride, const GuideOptions(), false);
    expect(data['variant'], true);
    final phone = GuideTransfer.restore(data);
    expect(phone.planVersion, 5);
    expect(phone.current.length, 2200);
    expect(phone.fix!.time, 2000);
  });
  test('Une interruption casque interrompt les morceaux suivants sans arrêter la voix de guidage', () async {
    const channel = MethodChannel('com.hollybike/guidance');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final actions = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      actions.add(call.method);
      if (call.method == 'prepareBriefing') return true;
      if (call.method == 'briefing') return 'paused';
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final voice = BriefingPlayer();
    await voice.play('Encore en mouvement', () => false);
    expect(actions, isEmpty);
    expect(
      await voice.play('Pause au pont. ' * 25, () => true),
      contains('suspendue'),
    );
    expect(actions, ['prepareBriefing', 'briefing']);
    expect(voice.active, isFalse);
  });
}
