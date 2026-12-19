import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/widgets/journey/upload_journey_menu.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends Fake implements AuthPersistence {
  AuthSession? user = AuthSession(
    token: '',
    refreshToken: '',
    deviceId: 'demo',
    email: 'rider@example.invalid',
    host: 'https://demo.invalid',
  );
  @override
  Future<AuthSession?> get currentSession async => user;
  @override
  Future<AuthSession?> find(SessionKey key) async => user;
  @override
  Future<AuthSession> fresh(AuthSession session) async => session;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('draft recovery is isolated per event and user, and an account change blocks calls', () async {
    SharedPreferences.setMockInitialValues({});
    final auth = _Auth();
    final client = DioClient(authPersistence: auth);
    addTearDown(client.dio.close);
    final key = auth.user!.key;
    final service = RoadbookService(client, key, 7, 3);
    addTearDown(service.close);
    expect(await service.save({'name': 'Bauges'}), isTrue);
    expect(
      (await RoadbookService(client, key, 7, 3).read())?['name'],
      'Bauges',
    );
    expect(await RoadbookService(client, key, 8, 3).read(), isNull);
    expect(await RoadbookService(client, key, 7, 2).read(), isNull);
    final requests = <RequestOptions>[];
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          handler.resolve(
            Response(
              requestOptions: request,
              data: <String, dynamic>{'meters': 730},
            ),
          );
        },
      ),
    );
    expect((await service.route({'profile': 'fast'}))['meters'], 730);
    expect(requests.single.uri.path, '/api/roadbooks/leg');
    auth.user = null;
    expect(await service.save({'name': 'Other'}), isFalse);
    expect((await service.route({})).containsKey('error'), isTrue);
    expect(requests.length, 1);
  });

  test(
    'a published roadbook is also a replayable route with no fake elevation',
    () {
      final file = jsonEncode({
        'type': 'Feature',
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [5.9, 45.6],
            [5.91, 45.62],
          ],
        },
        'properties': {
          'roadbook': {
            'version': 1,
            'doc': {'name': 'Bauges'},
          },
        },
      });
      expect(publishedRoadbook(file), isNotNull);
      expect(
        (jsonDecode(prepareReplay(file))['points'] as List).length,
        greaterThan(1),
      );
      expect(
        publishedRoadbook('{"type":"FeatureCollection","features":[]}'),
        isNull,
      );
      expect(publishedRoadbook('{"type":"Feature","properties":null}'), isNull);
    },
  );

  testWidgets(
    'a small phone still offers creation beside library and GPX import',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      NewJourneyType? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  selected = await showUploadJourneyMenu(
                    context,
                    position: const RelativeRect.fromLTRB(160, 170, 160, 50),
                  );
                },
                child: const Text('Ajouter'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      expect(find.text('Depuis un fichier GPX/GEOJSON'), findsOneWidget);
      await tester.tap(find.text('Créer un roadbook'));
      await tester.pumpAndSettle();
      expect(selected, NewJourneyType.roadbook);
      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Générer une balade'));
      await tester.pumpAndSettle();
      expect(selected, NewJourneyType.generator);
    },
  );
}
