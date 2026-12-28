import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/positions/service/ride_sharing.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const session = (
    host: 'example.test',
    deviceId: 'mobile',
    email: 'alex@example.test',
  );
  const journal = 'gps-123.open';
  final ui = RideSharing(session, 19);
  late RideSharing gps;
  final start = DateTime.utc(2026, 8, 24, 9);
  final initial = start.add(const Duration(hours: 4));
  final extended = initial.add(const Duration(minutes: 30));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    gps = RideSharing(session, 19);
  });

  Future<void> prepare({DateTime? end, DateTime? departure}) => ui.prepare(
    journal: journal,
    start: (departure ?? start).millisecondsSinceEpoch,
    end: end?.millisecondsSinceEpoch,
  );
  Future<bool> board(DateTime until, int revision) => ui.observe(
    start: start.millisecondsSinceEpoch,
    now: start.millisecondsSinceEpoch + revision,
    finish: extended.millisecondsSinceEpoch,
    originalFinish: initial.millisecondsSinceEpoch,
    sharingUntil: until.millisecondsSinceEpoch,
  );
  Future<bool> allowed(DateTime at) => gps.permits(journal, at, now: at);

  test('Aucune diffusion sans échéance ou journal du même compte et de la même sortie', () async {
    expect(await allowed(start), isFalse);
    await prepare();
    expect(await allowed(start), isFalse);
    await board(initial, 1);
    expect(await allowed(start), isTrue);
    expect(await gps.permits('gps-124.open', start, now: start), isFalse);
    expect(
      await RideSharing(session, 20).permits(journal, start, now: start),
      isFalse,
    );
    const other = (
      host: 'example.test',
      deviceId: 'mobile',
      email: 'lea@example.test',
    );
    expect(
      await RideSharing(other, 19).permits(journal, start, now: start),
      isFalse,
    );
    final prefs = await SharedPreferences.getInstance();
    final deadline = prefs.getKeys().firstWhere(
      (k) => k.endsWith('.${start.millisecondsSinceEpoch}'),
    );
    await prefs.setString(deadline, 'invalide');
    expect(await allowed(start), isFalse);
  });

  test(
    'Limite à quatre heures par défaut, vérifiée à la mesure et à l’envoi',
    () async {
      await prepare();
      await board(initial, 1);
      final before = initial.subtract(const Duration(milliseconds: 1));
      expect(await allowed(before), isTrue);
      expect(await allowed(initial), isFalse);
      expect(await gps.permits(journal, before, now: initial), isFalse);
      expect(await gps.permits(journal, initial, now: before), isFalse);
      expect(
        await gps.permits(
          journal,
          start,
          now: start.add(const Duration(seconds: 31)),
        ),
        isFalse,
      );
    },
  );

  test('Une fin plus tardive et la reprise du journal ne suffisent pas à prolonger le partage', () async {
    final shorter = initial.subtract(const Duration(minutes: 15));
    await prepare(end: shorter);
    await prepare(end: extended);
    await board(initial, 1);
    expect(await allowed(shorter), isFalse);
  });

  test('Le Groupe peut limiter le direct puis enregistrer un accord et son retrait, sans rejouer une réponse périmée', () async {
    await prepare(end: extended);
    await board(initial, 1);
    expect(await allowed(initial), isFalse);
    await board(extended, 2);
    expect(await allowed(initial), isTrue);
    expect(await allowed(extended), isFalse);
    await board(initial, 3);
    await board(extended, 2);
    expect(await allowed(initial), isFalse);
  });

  test(
    'Reconnexion du service GPS et contrôle du compte avant le premier envoi',
    () async {
      final client = DioClient(host: 'https://example.test/api');
      addTearDown(client.dio.close);
      var status = 503;
      var revision = 0;
      var until = initial;
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.method, 'GET');
            expect(request.path, '/events/19/group');
            expect(request.extra[AuthInterceptor.sessionKey], session);
            final response = Response<Map<String, dynamic>>(
              requestOptions: request,
              statusCode: status,
              data: {
                'self': 7,
                'phase': 'Now',
                'start': start.millisecondsSinceEpoch,
                'now': start.millisecondsSinceEpoch + ++revision,
                'finish': extended.millisecondsSinceEpoch,
                'originalFinish': initial.millisecondsSinceEpoch,
                'sharingUntil': until.millisecondsSinceEpoch,
              },
            );
            if (status != 200) {
              handler.reject(
                DioException(requestOptions: request, response: response),
              );
            } else {
              handler.resolve(response);
            }
          },
        ),
      );
      await prepare(end: extended);
      expect(await gps.refresh(client, journal, 7), isFalse);
      expect(await allowed(start), isFalse);
      status = 200;
      expect(await gps.refresh(client, journal, 7), isTrue);
      expect(await allowed(start), isTrue);
      expect(await allowed(initial), isFalse);
      until = extended;
      expect(await gps.refresh(client, journal, 7), isTrue);
      expect(await allowed(initial), isTrue);
      expect(await gps.refresh(client, journal, 42), isFalse);
      expect(await allowed(start), isFalse);
      expect(await gps.refresh(client, journal, 7), isTrue);
      status = 403;
      expect(await gps.refresh(client, journal, 7), isFalse);
      expect(await allowed(start), isFalse);
    },
  );

  test(
    'La permission reçue avant le démarrage reste liée à la date de départ',
    () async {
      await board(extended, 1);
      expect(await allowed(start), isFalse);
      await prepare(end: initial);
      expect(await allowed(initial), isTrue);
      await prepare(departure: start.subtract(const Duration(hours: 1)));
      await board(extended, 2);
      expect(await allowed(initial), isFalse);
    },
  );
}
