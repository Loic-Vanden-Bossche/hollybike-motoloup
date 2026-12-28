import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auto/auto_planner.dart';
import 'package:hollybike/auto/auto_tracks.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:hollybike/shared/http/dio_client.dart';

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

Future<Directory> _download(
  Directory root,
  int stamp, {
  int event = 8,
  bool split = false,
}) async {
  final dir = await Directory('${root.path}/ride-$stamp').create();
  final lines = [
    [
      [6, 45, 0],
      [6.01, 45, 800],
    ],
    if (split)
      [
        [6.2, 45, 0],
        [6.3, 45, 7800],
      ],
  ];
  final raw = jsonEncode(lines);
  await File('${dir.path}/step-0').writeAsString(raw);
  await File('${dir.path}/pack.json').writeAsString(
    jsonEncode({
      'version': 1,
      'saved': stamp,
      'date': stamp,
      'event': event,
      'owner': 3,
      'name': 'Sortie $event',
      'map': {'files': {}},
      'steps': [
        {
          'id': 12,
          'route': 14,
          'name': 'Col',
          'lines': lines.length,
          'bytes': raw.length,
          'meters': 800,
          'navigation': [
            {'avoidHighways': true},
            null,
          ],
          'schedule': [
            {'name': 'Pause', 'meters': 200, 'pause': 10, 'arrival': 85},
          ],
        },
      ],
    }),
  );
  return dir;
}

Matcher _error(String code) => throwsA(
  isA<PlatformException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.details, 'details', isNull)
      .having((e) => e.message, 'message', isNull),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AutoPlanner planner;
  late Directory root;
  late _Auth auth;
  late String owner;
  late GuideOptions prefs;
  late List<RequestOptions> requests;
  late bool offline, signOut;

  const start = {'fromLat': 45.0, 'fromLon': 6.0};
  const destination = {...start, 'lat': 45.09, 'lon': 6.0, 'label': 'Lac'};

  setUp(() async {
    root = await Directory.systemTemp.createTemp('holly-auto');
    addTearDown(() => root.delete(recursive: true));
    auth = _Auth();
    owner = accountFolder(auth.active!.key);
    prefs = const GuideOptions();
    requests = [];
    offline = signOut = false;
    final client = DioClient(authPersistence: auth);
    addTearDown(() => client.dio.close(force: true));
    client.addInterceptor(
      InterceptorsWrapper(
        onRequest: (req, handler) {
          requests.add(req);
          if (offline) {
            handler.reject(DioException(requestOptions: req));
            return;
          }
          if (signOut) auth.active = null;
          final data = req.data as Map;
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: req,
              data: req.path == '/fuel/stations'
                  ? {
                      'stations': [
                        for (final p in data['centers'])
                          {'point': p, 'ville': 'Lac'},
                      ],
                    }
                  : {
                      'shape': [data['start'], data['end']],
                      'meters': 12000,
                      'seconds': 480,
                    },
            ),
          );
        },
      ),
    );
    planner = AutoPlanner(
      client,
      directory: (_) async => root,
      options: () async => prefs,
    );
  });

  Future<List> list() async =>
      await planner.dispatch(MethodCall('list', {'account': owner})) as List;
  Future<Map> plan(Map args) async =>
      await planner.dispatch(MethodCall('plan', {'account': owner, ...args}))
          as Map;

  test(
    'sends only verified vector tiles for the selected visible leg',
    () async {
      final folder = await _download(root, 789);
      final manifest = File('${folder.path}/pack.json');
      final json = jsonDecode(await manifest.readAsString()) as Map;
      json['map'] = {
        'vector': 12,
        'files': {'v-7-65-43': 12, 'r-7-65-43': 12, 'v-12-2116-1473': 12},
      };
      await manifest.writeAsString(jsonEncode(json));
      for (final name in ['v-7-65-43', 'r-7-65-43']) {
        await File('${folder.path}/$name').writeAsBytes(List.filled(12, 0));
      }
      final key = (await list()).single['key'];
      final result = await plan({'key': key});
      expect(result['download'], 'ride-789');
      expect(result['vectorTiles'], {'v-7-65-43': 12});
      prefs = const GuideOptions(autoMap: false);
      final hidden = await plan({'key': key});
      expect(hidden.containsKey('download'), false);
      expect(hidden.containsKey('vectorTiles'), false);
      expect(requests, isEmpty);
    },
  );

  test('a completed download transfers to the service without touching open journals', () async {
    final folder = await _download(root, 123);
    final stage = await Directory('${root.path}/stage-456').create();
    final journal = await File('${root.path}/gps-42.open').writeAsString('gps');
    final entry = (await list()).single;
    expect(entry.keys, unorderedEquals(['title', 'detail', 'key']));
    expect(entry['key'], matches(RegExp(r'^[a-f0-9]{64}$')));
    expect(entry['title'], 'Col');
    expect(entry['detail'], contains('Sortie 8'));
    final result = await plan({'key': entry['key']});
    expect(result['account'], owner);
    expect(result['event'], 8);
    expect(result['step'], 12);
    expect(result['online'], false);
    expect(result['network'], false);
    expect(result['voice'], false);
    expect(result['meters'], 800);
    expect(result['frame']['auto']['route'], isNotEmpty);
    final session = GuideTransfer.restore(result);
    expect(session.original.avoidHighways, true);
    expect(session.original.checkpoints.single.name, 'Pause');
    expect(await stage.exists(), true);
    expect(await journal.readAsString(), 'gps');
    await folder.delete(recursive: true);
    await expectLater(plan({'key': entry['key']}), _error('unavailable'));
    expect(requests, isEmpty);
  });

  test(
    'tracks remain separate across GPS gaps, even on repeated downloads',
    () async {
      await _download(root, 111, split: true);
      await _download(root, 222, split: true);
      final broken = await _download(root, 333, event: 10);
      await File('${broken.path}/step-0').writeAsString('[]');
      final items = await list();
      expect(items, hasLength(2));
      expect(items.first['key'], isNot(items.last['key']));
      final result = await plan({'key': items.last['key']});
      final route = GuideTransfer.restore(result).original;
      expect(route.length, 7800);
      expect(route.path.first.x, 6.2);
      expect(route.checkpoints, isEmpty);
      expect(requests, isEmpty);
    },
  );

  test(
    'all downloads can be started and a pinned step is listed first',
    () async {
      for (var i = 1; i < 9; i++) {
        await _download(root, 100 + i, event: i);
      }
      final items = await list();
      expect(items, hasLength(8));
      expect(items.first['detail'], contains('Sortie 8'));
      expect(items.last['detail'], contains('Sortie 1'));
      expect((await plan({'key': items.last['key']}))['event'], 1);
      final old = (await autoTracks(root, 'account')).last;
      await pinAutoStep(root, autoStep(old.pack, old.index));
      expect((await list()).first['detail'], contains('Épinglé'));
      expect((await list()).first['key'], items.last['key']);
      await pinAutoStep(root, null);
      expect((await list()).first['key'], items.first['key']);
    },
  );

  test(
    'a route uses the selected profile, exclusions and private display',
    () async {
      prefs = const GuideOptions(autoMap: false);
      final result = await plan({
        ...destination,
        'profile': 'scenic',
        'avoidHighways': true,
        'avoidTolls': true,
      });
      final req = requests.single;
      expect(req.uri.toString(), 'https://club.test/api/roadbooks/leg');
      expect(req.data['profile'], 'scenic');
      expect(req.data['avoidHighways'], true);
      expect(req.data['avoidTolls'], true);
      expect(result['online'], true);
      expect(result['title'], 'Lac');
      expect(result['seconds'], 480);
      expect(result['frame']['auto']['private'], true);
      expect(result['frame']['auto']['route'], isNull);
      expect(GuideTransfer.restore(result).original.path.last.y, 45.09);
    },
  );

  test(
    'loop uses road waypoints and three winding legs ending at the start',
    () async {
      final result = await plan({...start, 'loopKm': 40, 'variant': 1});
      expect(requests, hasLength(4));
      expect(requests.first.path, '/fuel/stations');
      for (final req in requests.skip(1)) {
        expect(req.data['profile'], 'winding');
        expect(req.data['avoidHighways'], true);
        expect(req.data['avoidTolls'], true);
      }
      final path = GuideTransfer.restore(result).original.path;
      expect(path.first.coordinates, path.last.coordinates);
      expect(result['seconds'], 1440);
    },
  );

  test('no server contact for stale accounts, invalid requests or disabled background', () async {
    expect(await planner.dispatch(const MethodCall('check')), owner);
    await expectLater(
      plan({...destination, 'account': 'other'}),
      _error('auth'),
    );
    await expectLater(plan({...destination, 'lat': 48}), _error('too_far'));
    await expectLater(plan({...destination, 'lat': 95}), _error('unavailable'));
    await expectLater(plan({...start, 'loopKm': 300}), _error('unavailable'));
    prefs = const GuideOptions(background: false);
    await expectLater(plan(destination), _error('background'));
    auth.active = null;
    expect(await planner.dispatch(const MethodCall('check')), isNull);
    await expectLater(list(), _error('auth'));
    expect(requests, isEmpty);
  });

  test(
    'network failure and logout during calculation do not expose the request',
    () async {
      offline = true;
      await expectLater(plan(destination), _error('offline'));
      offline = false;
      signOut = true;
      await expectLater(plan(destination), _error('auth'));
    },
  );
}
