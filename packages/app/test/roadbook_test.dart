import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/widgets/journey/upload_journey_menu.dart';
import 'package:hollybike/journey/roadbook/club_places_service.dart';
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

  test('club map requests are scoped to the current session, including private photos', () async {
    final auth = _Auth();
    final client = DioClient(authPersistence: auth);
    addTearDown(client.dio.close);
    final places = ClubPlacesService(client, auth.user!.key);
    addTearDown(places.close);
    final requests = <RequestOptions>[];
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          if (request.path == '/places/42') auth.user = null;
          final photo = request.responseType == ResponseType.bytes;
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: request.method == 'POST' ? 204 : 200,
              data: photo ? <int>[1, 2, 3] : <Object>[],
            ),
          );
        },
      ),
    );
    expect(await places.perform({'op': 'list', 'after': 23}), isEmpty);
    expect(requests.single.uri.path, '/api/places');
    expect(requests.single.uri.queryParameters['after'], '23');
    expect(await places.perform({'op': 'locations'}), isEmpty);
    expect(requests.last.uri.path, '/api/places/locations');
    expect(
      await places.perform({
        'op': 'directions',
        'point': [5, 96],
      }),
      isNull,
    );
    expect(await places.perform({'op': 'photo', 'id': 42, 'post': 3}), 'AQID');
    expect(requests.last.uri.path, '/api/places/42/photos/3');
    final remove = {'action': 'delete', 'id': 21, 'revision': 1};
    expect(await places.perform({'op': 'write', 'change': remove}), {
      'deleted': true,
    });
    expect(requests.last.data, remove);
    expect(await places.perform({'op': 'read', 'id': 'bad'}), isNull);
    // An account switch during a request must also suppress the response.
    expect(await places.perform({'op': 'read', 'id': 42}), contains('error'));
    expect(await places.perform({'op': 'list', 'after': 0}), contains('error'));
    expect(await places.perform({'op': 'locations'}), contains('error'));
    expect(requests.length, 5);
  });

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
                  selected = await showUploadJourneyMenu(context);
                },
                child: const Text('Ajouter'),
              ),
            ),
          ),
        ),
      );
      for (final (category, option, type) in [
        ('Créer', 'Créer un roadbook', NewJourneyType.roadbook),
        ('Créer', 'Générer un parcours', NewJourneyType.generator),
        ('Réutiliser', 'Bibliothèque de parcours', NewJourneyType.library),
        ('Réutiliser', 'Mes trajets enregistrés', NewJourneyType.userJourney),
        ('Importer', 'Fichier GPX ou GeoJSON', NewJourneyType.file),
        ('Importer', 'Depuis un outil externe', NewJourneyType.external),
      ]) {
        await tester.tap(find.text('Ajouter'));
        await tester.pumpAndSettle();
        expect(find.text(option), findsNothing);
        await tester.tap(find.text(category));
        await tester.pumpAndSettle();
        await tester.tap(find.text(option));
        await tester.pumpAndSettle();
        expect(selected, type);
      }
    },
  );
}
