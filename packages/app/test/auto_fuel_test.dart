import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auto/auto_fuel.dart';
import 'package:hollybike/auto/auto_planner.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

Location _point(num north, [num east = 0]) =>
    Location(6 + east / 78627, 45 + north / 111195);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AutoFuel fuel;
  late DioClient client;
  late GuideSession session;
  late Directory root;
  late _Auth auth;
  late Map<String, Object> identity;
  late List<RequestOptions> requests;
  late List<bool> updates;
  late int now;
  late bool signOut, failRoute;
  const preference = 'fuel.https://club.test.3';

  Map station(
    int id,
    Location location, {
    String grade = 'E10',
    bool card = true,
  }) => {
    'id': id,
    'point': location.coordinates,
    'ville': 'Lac',
    'brand': 'Station $id',
    'card': card,
    'fuels': {
      grade: {'price': 1.84, 'updated': now},
    },
  };

  Future<String> search() async {
    await fuel.action('autoFuel');
    expect(fuel.state['status'], 'ready', reason: fuel.state.toString());
    expect(fuel.state['type'], 'E10');
    final station = (fuel.state['stations'] as List).single;
    expect(station['title'], 'Station 1 · Lac');
    expect(station['detail'], contains('1,840 €/L'));
    return 'autoFuel:${station['key']}';
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('holly-auto-fuel');
    addTearDown(() => root.delete(recursive: true));
    await File('${root.path}/personal-owner').writeAsString('3');
    auth = _Auth();
    now = DateTime.now().millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({
      preference: jsonEncode({
        'fuel': 'E10',
        'card': true,
        'bike': {'tank': 18, 'reserve': 30},
        'consumption': 6,
        'reading': {'time': now, 'key': 'step:12', 'limit': 120000},
      }),
    });
    updates = [];
    requests = [];
    signOut = failRoute = false;
    identity = {
      'account': accountFolder(auth.active!.key),
      'network': true,
      'event': 8,
      'step': 12,
    };
    session = GuideSession(
      GuideRoute.read({
        'points': [
          for (final n in [0, 1000, 3000]) [..._point(n).coordinates, n],
        ],
        'navigation': {'avoidHighways': true},
        'schedule': [
          {'meters': 2400, 'pause': 5, 'name': 'Point de rencontre'},
        ],
      }),
    )..accept(GuideFix(_point(300), now, 3, 0, 0), now);
    client = DioClient(authPersistence: auth);
    addTearDown(() => client.dio.close(force: true));
    client.addInterceptor(
      InterceptorsWrapper(
        onRequest: (req, handler) {
          requests.add(req);
          if (signOut) auth.active = null;
          final data = req.data as Map;
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: req,
              data: req.path == '/fuel/stations'
                  ? {
                      'stations': [
                        station(1, _point(1000, 200)),
                        station(2, _point(400), grade: 'SP98'),
                        station(3, _point(500), card: false),
                        // Behind this rider, nearest in free mode.
                        station(4, _point(50)),
                      ],
                    }
                  : {
                      'shape': [
                        data['start'],
                        _point(1000, 200).coordinates,
                        data['end'],
                      ],
                      'meters': failRoute ? 60000 : 2142,
                      'seconds': 180,
                      'toPumpMeters': 728,
                      'extraSeconds': 50,
                      'extraMeters': 42,
                    },
            ),
          );
        },
      ),
    );
    fuel = AutoFuel(
      session: session,
      data: identity,
      changed: updates.add,
      clock: () => now,
      client: client,
      directory: (_) async => root,
    );
    addTearDown(fuel.dispose);
  });

  test('graded shortlist uses rounded observations; detour returns to the original and can be removed', () async {
    expect((await fuel.loadRange())!.remaining(300), 119700);
    final command = await search();
    expect(requests.single.path, '/fuel/stations');
    expect((requests.single.data['centers'] as List).first, [6.0, 45.0]);
    expect(fuel.state['canAdd'], true);
    await fuel.action(command);
    expect(fuel.state['status'], 'added', reason: fuel.state.toString());
    expect(fuel.state['active'], true);
    expect(fuel.state['canCancel'], true);
    expect(requests.last.path, '/fuel/route');
    expect(requests.last.data['stationId'], 1);
    expect(requests.last.data['avoidHighway'], true);
    // The usual +1500m exit would skip the planned stop at 2400m.
    expect(session.detour!.selection.exit, 2400);
    expect(session.current.checkpoints.last.name, 'Point de rencontre');
    expect(
      session.current.path.last.coordinates,
      session.original.path.last.coordinates,
    );
    expect(updates.last, true);
    await fuel.action('autoFuelCancel');
    expect(session.current, same(session.original));
    expect(session.awaitingFix, true);
    expect(fuel.state['active'], false);
    expect(updates.where((update) => update), hasLength(2));
    expect(requests, hasLength(2));
  });

  test(
    'free ride returns compatible nearby pumps without changing a route',
    () async {
      final planner = AutoPlanner(client, directory: (_) async => root);
      final result = await planner.dispatch(
        MethodCall('fuel', {
          'account': identity['account'],
          'fromLat': 45.0,
          'fromLon': 6.0,
        }),
      ) as Map;
      expect(result['type'], 'E10');
      final items = result['stations'] as List;
      expect(items, hasLength(2));
      expect(items.first['point'], _point(50).coordinates);
      expect(items.first['detail'], contains('à vol d’oiseau'));
      expect(requests, hasLength(1));
    },
  );

  test('a previous list or a changed bike cannot authorize a detour', () async {
    final stale = await search();
    await fuel.action('autoFuelClear');
    await fuel.action(stale);
    expect(fuel.state['status'], 'error');
    final current = await search();
    await (await SharedPreferences.getInstance()).setString(
      preference,
      jsonEncode({'fuel': 'SP98'}),
    );
    await fuel.action(current);
    expect(requests.every((req) => req.path == '/fuel/stations'), true);
    expect(session.detour, isNull);
  });

  test('a fresh fix does not revive expired station offers', () async {
    final command = await search();
    now += 90000;
    session.accept(GuideFix(_point(300), now, 3, 0, 0), now);
    expect(fuel.state['canAdd'], true);
    expect(fuel.state['stations'], isEmpty);
    await fuel.action(command);
    expect(fuel.state['status'], 'error');
    expect(requests, hasLength(1));
    expect(session.detour, isNull);
  });

  test('a lost signal or moving rider cannot install a detour', () async {
    final choice = await search();
    now += 11000;
    expect(fuel.state['stations'], isEmpty);
    await fuel.action(choice);
    session.accept(GuideFix(_point(350), now, 3, 12, 0), now);
    expect(fuel.state['canAdd'], false);
    await fuel.action(await search());
    expect(requests, hasLength(2));
    expect(session.detour, isNull);
  });

  test('a broken route or a sign-out while computing leaves the current route alone', () async {
    final first = await search();
    failRoute = true;
    await fuel.action(first);
    expect(fuel.state['status'], 'error');
    final second = await search();
    failRoute = false;
    signOut = true;
    await fuel.action(second);
    expect(fuel.state['status'], 'error');
    expect(session.current, same(session.original));
    expect(updates, isNot(contains(true)));
  });

  test('downloaded stations are read-only and no offline GPS points are transmitted', () async {
    identity['network'] = false;
    final folder = await Directory('${root.path}/ride-123').create();
    await File('${folder.path}/step-0').writeAsString('[]');
    await File('${folder.path}/pack.json').writeAsString(
      jsonEncode({
        'version': 1,
        'event': 8,
        'saved': 123,
        'date': 123,
        'owner': 3,
        'name': 'Ride',
        'map': {'files': {}},
        'steps': [
          {'id': 12, 'route': 14, 'lines': 1, 'name': 'Col', 'bytes': 2},
        ],
        'stations': [station(1, _point(1000, 200))],
      }),
    );
    final choice = await search();
    expect(fuel.state['canAdd'], false);
    expect(
      (fuel.state['stations'] as List).single['detail'],
      contains('hors ligne'),
    );
    await fuel.action(choice);
    expect(requests, isEmpty);
    expect(session.detour, isNull);
  });
}
