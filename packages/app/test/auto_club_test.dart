import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auto/auto_planner.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Auth extends Fake implements AuthPersistence {
  AuthSession? active = AuthSession(
    token: 'test',
    refreshToken: 'test',
    deviceId: 'phone',
    email: 'rider@example.test',
    host: 'https://club.test',
  );

  @override
  Future<AuthSession?> get currentSession async => active;

  @override
  Future<AuthSession?> find(SessionKey key) async =>
      active?.key == key ? active : null;

  @override
  Future<AuthSession> fresh(AuthSession session) async => session;
}

const _date = '2026-06-13T10:00:00Z';
const _trackUrl = 'https://storage.test/current.geojson';

Map<String, dynamic> _details({
  int event = 42,
  String status = 'Now',
  String? role = 'Member',
  String? file = _trackUrl,
}) => {
  'event': {
    'id': event,
    'name': 'Tour des Bauges',
    'status': status,
    'owner': {
      'id': 8,
      'username': 'Organisateur',
      'scope': 'User',
      'status': 'Enabled',
    },
    'start_date_time': _date,
    'create_date_time': _date,
    'update_date_time': _date,
  },
  if (role != null)
    'callerParticipation': {
      'userId': 12,
      'role': role,
      'joinedDateTime': _date,
      'hasRecordedPositions': false,
    },
  'previewParticipants': [],
  'previewParticipantsCount': 3,
  'current_step_id': 2,
  'journey_steps': [
    for (final id in [1, 2])
      {
        'id': id,
        'journey_id': 10 + id,
        'position': id,
        'is_current': id == 2,
        'name': 'Étape $id',
        'pauses': [0, 15, 0],
        'journey': {
          'id': 10 + id,
          'file': id == 2 ? file : 'https://storage.test/past.geojson',
        },
      },
  ],
};

const _track = '''
{
  "type":"Feature",
  "geometry":{"type":"LineString","coordinates":[[6,45],[6.02,45],[6.04,45]]},
  "properties":{"roadbook":{"version":1,"doc":{"stops":[
    {"name":"A","kind":"via","pause":0},
    {"name":"Relais","kind":"fuel","pause":5},
    {"name":"B","kind":"via","pause":0}
  ]},"sections":[{"end":1,"seconds":120},{"end":2,"seconds":120}]}}
}
''';

Matcher _error(String code) => throwsA(
  isA<PlatformException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.message, 'message', isNull)
      .having((e) => e.details, 'details', isNull),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Auth auth;
  late AutoPlanner planner;
  late String account;
  late GuideOptions prefs;
  late Map<String, dynamic> response;
  late List<RequestOptions> api;
  late List<http.BaseRequest> downloads;
  late bool offline, signOutOnApi, signOutOnDownload;

  setUp(() {
    auth = _Auth();
    account = accountFolder(auth.active!.key);
    prefs = const GuideOptions();
    api = [];
    downloads = [];
    offline = signOutOnApi = signOutOnDownload = false;
    response = _details();
    final client = DioClient(authPersistence: auth);
    addTearDown(() => client.dio.close(force: true));
    client.addInterceptor(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          api.add(request);
          if (offline) {
            handler.reject(DioException(requestOptions: request));
            return;
          }
          if (signOutOnApi) auth.active = null;
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: request,
              data: response,
            ),
          );
        },
      ),
    );
    planner = AutoPlanner(client, options: () async => prefs);
  });

  Future<List> clubs() async =>
      await planner.dispatch(MethodCall('clubs', {'account': account})) as List;
  Future<Map> plan({
    String id = '42',
    int status = 200,
    String text = _track,
  }) => http.runWithClient(
    () async => await planner.dispatch(
      MethodCall('plan', {'club': id, 'account': account}),
    ) as Map,
    () => MockClient.streaming((request, _) async {
      downloads.add(request);
      if (signOutOnDownload) auth.active = null;
      return http.StreamedResponse(Stream.value(utf8.encode(text)), status);
    }),
  );

  test('only current participations appear, with legacy compatibility and a six-row limit', () async {
    response = {
      'data': [
        for (final status in ['Scheduled', 'Pending', 'Cancelled', 'Finished'])
          {
            'id': 1,
            'status': status,
            'caller_registration': 'joined',
            'name': 'Autre',
          },
        for (final seat in ['waiting', 'offered', null])
          {
            'id': 2,
            'status': 'Now',
            'caller_registration': seat,
            'name': 'Attente',
          },
        {'id': 0, 'status': 'Now', 'name': 'Invalide'},
        {'id': 3, 'status': 'Now', 'name': 'Ancienne API'},
        for (int id = 4; id <= 12; id++)
          {
            'id': id,
            'status': 'Now',
            'name': 'Sortie $id',
            'caller_registration': 'joined',
            'description': 'Privé',
          },
      ],
    };
    final rows = await clubs();
    expect(rows.map((r) => r['key']), ['3', '4', '5', '6', '7', '8']);
    expect(rows.first.keys, unorderedEquals(['key', 'title', 'detail']));
    expect(rows.toString(), isNot(contains('Privé')));
    expect(api.single.uri.path, '/api/events/participating');
    expect(api.single.extra[AuthInterceptor.sessionKey], auth.active!.key);
    expect(api.single.queryParameters, isNot(contains('participant_id')));
    expect(downloads, isEmpty);
  });

  for (final role in ['Member', 'Organizer']) {
    test(
      '$role starts only the current stage with the caller identity and edited fuel pause',
      () async {
        response = _details(role: role);
        final result = await plan();
        expect(api.single.uri.path, '/api/events/42/details');
        expect(api.single.extra[AuthInterceptor.sessionKey], auth.active!.key);
        expect(downloads.single.url.toString(), _trackUrl);
        expect(downloads.single.followRedirects, isFalse);
        expect(downloads.single.headers.containsKey('Authorization'), isFalse);
        expect(result['account'], account);
        expect(result['event'], 42);
        expect(result['step'], 2);
        expect(result['title'], 'Étape 2');
        expect(result['crewEnabled'], isTrue);
        expect(result['crewSelf'], 12);
        expect(result['network'], isTrue);
        expect(result.toString(), isNot(contains('storage.test')));
        final route = GuideTransfer.restore(result).original;
        expect(route.checkpoints[1].kind, 'fuel');
        expect(route.checkpoints[1].pause, 15);
        expect(route.checkpoints.last.seconds, 1140);
      },
    );
  }

  test(
    'leaving, finishing or losing the active route never opens an old stage',
    () async {
      for (final details in [
        _details(role: null),
        _details(status: 'Finished'),
        _details(file: null),
      ]) {
        response = details;
        await expectLater(plan(), _error('stage'));
      }
      expect(downloads, isEmpty);
    },
  );

  test('stale picker, disabled background guidance and invalid IDs cannot start a request', () async {
    await expectLater(plan(id: '0'), _error('unavailable'));
    await expectLater(plan(id: 'other'), _error('unavailable'));
    prefs = const GuideOptions(background: false);
    await expectLater(plan(), _error('background'));
    account = 'other';
    await expectLater(clubs(), _error('auth'));
    await expectLater(plan(), _error('auth'));
    expect(api, isEmpty);
    expect(downloads, isEmpty);
  });

  test(
    'an account change discards pending selections and downloaded routes',
    () async {
      final original = auth.active;
      signOutOnApi = true;
      response = {
        'data': [
          {'id': 42, 'status': 'Now', 'name': 'Tour'},
        ],
      };
      await expectLater(clubs(), _error('auth'));
      auth.active = original;
      response = _details();
      await expectLater(plan(), _error('auth'));
      expect(downloads, isEmpty);
      auth.active = original;
      signOutOnApi = false;
      signOutOnDownload = true;
      await expectLater(plan(), _error('auth'));
      expect(downloads, hasLength(1));
    },
  );

  test('wrong event, unsafe URL, redirects and malformed tracks fail without exposing their details', () async {
    for (final details in [
      _details(event: 43),
      _details(file: 'http://storage.test/track'),
      _details(file: 'https://user@storage.test/track'),
    ]) {
      response = details;
      await expectLater(plan(), _error('unavailable'));
    }
    expect(downloads, isEmpty);
    response = _details();
    await expectLater(plan(status: 302), _error('unavailable'));
    await expectLater(plan(text: '{}'), _error('unavailable'));
    offline = true;
    await expectLater(clubs(), _error('offline'));
    await expectLater(plan(), _error('offline'));
    expect(downloads, hasLength(2));
  });
}
