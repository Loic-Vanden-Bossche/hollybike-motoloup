import 'dart:async';
import 'dart:convert';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/auth/guards/auth_guard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/guards/auth_stream.dart';
import 'package:hollybike/auth/services/auth_api.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/services/auth_repository.dart';
import 'package:hollybike/auth/services/auth_session_repository.dart';
import 'package:hollybike/auth/services/session_store.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/types/invitation_preview.dart';
import 'package:hollybike/auth/types/signup_dto.dart';
import 'package:hollybike/auth/types/expired_session_exception.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/services/profile_api.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/websocket/websocket_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Profiles extends Fake implements ProfileRepository {}

class _Signup extends Fake implements AuthApi {
  DioException? error;

  @override
  Future<AuthSession> signup(String host, SignupDto dto) async {
    if (error case final failure?) throw failure;
    return _session('new');
  }
}

class _Profile extends Fake implements Profile {
  @override
  int get id => 7;
}

class _FlakyProfiles extends Fake implements ProfileApi {
  int calls = 0;
  @override
  Future<Profile> getProfile(AuthSession session) async {
    if (++calls == 1) {
      throw DioException(requestOptions: RequestOptions(path: '/users/me'));
    }
    return _Profile();
  }
}

class _Storage extends Fake implements FlutterSecureStorage {
  String? value;
  int blockedReads = 0;
  bool blockWrites = false;
  PlatformException? brokenKey;
  int resets = 0;
  SecureStorageUpgradeStatus report = const SecureStorageUpgradeStatus(
    state: SecureStorageUpgradeState.ok,
  );

  @override
  Future<SecureStorageUpgradeStatus> checkUpgradeStatus({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => report;

  @override
  Future<bool> containsKey({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    expect(key, 'sessions-store');
    expect(aOptions?.toMap()['resetOnError'], 'true');
    expect(aOptions?.preferencesKeyPrefix, 'hollybike_recovery');
    expect(aOptions?.storageNamespace, isNull);
    resets++;
    brokenKey = null;
    return false;
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    expect(aOptions?.toMap()['resetOnError'], isNot('true'));
    if (blockedReads-- > 0) throw PlatformException(code: 'locked');
    if (brokenKey != null) throw brokenKey!;
    return value;
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (blockWrites) throw PlatformException(code: 'locked');
    expect(aOptions?.toMap()['resetOnError'], isNot('true'));
    if (brokenKey != null) throw brokenKey!;
    this.value = value;
  }
}

class _Api implements HttpClientAdapter {
  final FutureOr<ResponseBody> Function(RequestOptions) respond;
  _Api(this.respond);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await requestStream?.drain<void>();
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _reply(int status, [Object data = 'ok']) =>
    ResponseBody.fromString(
      data is String ? data : jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: [
          data is String ? 'text/plain' : Headers.jsonContentType,
        ],
      },
    );

AuthSession _session(String name, {String? token}) => AuthSession(
  host: 'https://ride.invalid:444',
  email: '$name@example.invalid',
  token: token ?? name,
  refreshToken: 'refresh-$name',
  deviceId: 'device-$name',
);

String _jwt(int seconds) {
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + seconds;
  return 'header.${base64Url.encode(utf8.encode(jsonEncode({'exp': exp})))}.sig';
}

ResponseBody _rotated(RequestOptions options) => _reply(200, {
  'deviceId': options.data['device'],
  'token': 'next-${options.data['device']}',
  'refresh_token': 'next-${options.data['token']}',
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final alice = _session('alice');
  final bob = _session('bob');
  late _Storage storage;
  late Dio refresh;
  late AuthPersistence persistence;
  late Dio api;

  AuthPersistence engine({bool background = false}) => AuthPersistence.isolated(
    store: SessionStore(storage: storage),
    client: refresh,
    background: background,
  );

  AuthBloc bloc([AuthApi? client]) {
    final auth = AuthBloc(
      authRepository: AuthRepository(
        authApi: client ?? AuthApi(),
        authPersistence: persistence,
      ),
      authSessionRepository: AuthSessionRepository(),
      profileRepository: _Profiles(),
    );
    addTearDown(auth.close);
    return auth;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = _Storage();
    refresh = Dio()..httpClientAdapter = _Api(_rotated);
    persistence = engine();
    api = Dio();
    api.interceptors.add(
      AuthInterceptor(dio: api, authPersistence: persistence),
    );
    api.httpClientAdapter = _Api((_) => _reply(200));
    await persistence.signIn(alice);
  });

  test(
    'seule la session annoncée peut prendre le relais après la déconnexion',
    () async {
      await persistence.signIn(bob);
      await expectLater(persistence.removeSession(bob), throwsStateError);
      expect((await engine().restore())?.key, bob.key);
      await persistence.removeSession(bob, successor: alice.key);
      expect((await engine().restore())?.key, alice.key);
      await persistence.signIn(bob);
      await persistence.removeSession(bob, quitAll: true);
      expect(await engine().restore(), isNull);
      expect(await persistence.sessions, isEmpty);
    },
  );

  test(
    'une invitation est vérifiée sans partager les informations de saisie',
    () async {
      const link = {
        'host': 'https://club.invalid',
        'verify': 'test',
        'association': '2',
        'invitation': '3',
        'role': 'User',
        'email': 'new@example.invalid',
        'username': 'Test',
        'password': 'test',
      };
      final client = Dio()
        ..httpClientAdapter = _Api((request) {
          expect(request.data, {
            'verify': 'test',
            'association': 2,
            'invitation': 3,
            'role': 'User',
          });
          expect(request.followRedirects, isFalse);
          return _reply(200, {
            'name': 'Les Virages',
            'role': 'User',
            'logo': 'file:///private',
          });
        });
      final result = await InvitationPreview.load(link, client: client);
      expect(result?.name, 'Les Virages');
      expect(result?.role, 'Membre');
      expect(result?.logo, isNull);
      expect(result?.club, isNull);
      client.httpClientAdapter = _Api(
        (_) => _reply(200, {
          'name': 'Les Virages',
          'role': 'User',
          'logo': 'https://club.invalid/mark',
          'brand': {
            'tagline': 'Ensemble',
            'images': {'darkLogo': 'file:///private'},
            'day': {'action': '#99563f'},
            'effect': 'grenat',
            'effectIntensity': 65,
          },
        }),
      );
      final custom = await InvitationPreview.load(link, client: client);
      expect(custom?.club?.day['action'], '#99563f');
      expect(custom?.club?.effect.name, 'grenat');
      expect(custom?.club?.effectIntensity, 65);
      expect(custom?.club?.tagline, 'Ensemble');
      expect(custom?.club?.darkLogo, isNull);
      expect(custom?.club?.logo(true), 'https://club.invalid/mark');
      client.httpClientAdapter = _Api((_) => _reply(410));
      await expectLater(
        InvitationPreview.load(link, client: client),
        throwsA(isA<InvalidInvitation>()),
      );
      client.httpClientAdapter = _Api((_) => _reply(404));
      expect(await InvitationPreview.load(link, client: client), isNull);
    },
  );

  test('un réseau indisponible, une invitation expirée et une session perdue sont distingués', () async {
    final client = _Signup();
    final auth = bloc(client);
    await auth.stream.firstWhere((s) => s is AuthConnected);
    Future<SignupFailure> submit() async {
      final result = auth.stream.firstWhere((s) => s is SignupFailure);
      auth.add(
        AuthSignup(
          host: alice.host,
          signupDto: const SignupDto(
            verify: 'test',
            username: 'Test',
            email: 'new@example.invalid',
            password: 'test',
            association: 1,
            role: 'User',
            invitation: 4,
          ),
        ),
      );
      return await result as SignupFailure;
    }

    final request = RequestOptions(path: '/api/auth/signin');
    client.error = DioException(requestOptions: request);
    expect((await submit()).message, contains('réseau'));
    client.error = DioException(
      requestOptions: request,
      response: Response(requestOptions: request, statusCode: 404),
    );
    expect((await submit()).message, contains('expiré'));
    client.error = null;
    storage.blockWrites = true;
    final created = await submit();
    expect(created.authSession?.key, alice.key);
    expect(created.suggestLogin, isTrue);
    expect(created.message, contains('compte est créé'));
  });

  test(
    'update migrates legacy preferences once and keeps valid entries',
    () async {
      storage.value = null;
      final old = alice.asMap()..remove('email');
      SharedPreferences.setMockInitialValues({
        'sessions-store': [jsonEncode(old), 'damaged', bob.toJson()],
      });
      final restored = await persistence.restore();
      expect(restored?.deviceId, alice.deviceId);
      expect(
        (await SharedPreferences.getInstance()).containsKey('sessions-store'),
        isFalse,
      );
      expect((await engine().sessions).length, 2);
      expect(await engine().restore(), restored);
    },
  );

  test(
    'a locked store offers retry, then restores without signing in',
    () async {
      storage.blockedReads = 2;
      final auth = bloc();
      await auth.stream.firstWhere((s) => s is AuthStorageUnavailable);
      expect((auth.state as AuthStorageUnavailable).canReconnect, isFalse);
      final connected = auth.stream.firstWhere((s) => s is AuthConnected);
      auth.add(AuthRestore());
      expect((await connected).authSession, alice);
      expect(persistence.isDisconnected, isFalse);
      expect(storage.resets, 0);
    },
  );

  void orphanKey() {
    storage.brokenKey = PlatformException(code: 'Exception encountered');
    storage.report = const SecureStorageUpgradeStatus(
      state: SecureStorageUpgradeState.legacyDataUnreadable,
      reason: SecureStorageUpgradeReason.decryptFailed,
      entryCount: 1,
    );
  }

  test('a malformed legacy value cannot block a fresh sign-in', () async {
    storage.value = null;
    SharedPreferences.setMockInitialValues({'sessions-store': 'damaged'});
    expect(await persistence.restore(), isNull);
    await persistence.signIn(bob);
    expect(await engine().restore(), bob);
  });

  test('an orphaned wrapping key can remain even without a session', () async {
    storage.value = null;
    storage.brokenKey = PlatformException(
      code: 'Exception encountered',
      message: 'Migration failed after algorithm change (Invalid key)',
    );
    await expectLater(persistence.restore(), throwsA(isA<UnreadableSession>()));
    expect(storage.resets, 0);
    expect(await persistence.restore(reconnect: true), isNull);
    expect(storage.resets, 1);
  });

  test('missing markers alone never authorize recovery', () async {
    storage.report = const SecureStorageUpgradeStatus(
      state: SecureStorageUpgradeState.legacyDataUnreadable,
      reason: SecureStorageUpgradeReason.missingAlgorithmMarkers,
      entryCount: 1,
    );
    storage.brokenKey = PlatformException(code: 'locked');
    await expectLater(
      persistence.restore(reconnect: true),
      throwsA(isA<PlatformException>()),
    );
    storage.brokenKey = PlatformException(
      code: 'Exception encountered',
      details: 'javax.crypto.AEADBadTagException',
    );
    await expectLater(persistence.restore(), throwsA(isA<UnreadableSession>()));
    expect(storage.resets, 0);
  });

  test('a phone locked again before confirmation keeps its sessions', () async {
    orphanKey();
    final auth = bloc();
    await auth.stream.firstWhere((s) => s is AuthStorageUnavailable);
    storage.report = const SecureStorageUpgradeStatus(
      state: SecureStorageUpgradeState.unknown,
      reason: SecureStorageUpgradeReason.authenticationRequired,
    );
    final failed = auth.stream.firstWhere((s) => s is AuthStorageUnavailable);
    auth.add(AuthRestore.reconnect());
    expect((await failed as AuthStorageUnavailable).canReconnect, isFalse);
    expect(storage.resets, 0);
  });

  test('recovery rechecks the key and keeps any readable sessions', () async {
    await persistence.signIn(bob);
    orphanKey();
    final auth = bloc();
    await auth.stream.firstWhere((s) => s is AuthStorageUnavailable);
    storage.brokenKey = null;
    final connected = auth.stream.firstWhere((s) => s is AuthConnected);
    auth.add(AuthRestore.reconnect());
    expect((await connected).authSession, bob);
    expect(await engine().sessions, [bob, alice]);
    expect(storage.resets, 0);
  });

  test('a background engine cannot reset a broken session store', () async {
    orphanKey();
    await expectLater(
      engine(background: true).restore(reconnect: true),
      throwsA(isA<UnreadableSession>()),
    );
    expect(storage.resets, 0);
  });

  test('failed recovery never advances past the startup guard', () async {
    orphanKey();
    final auth = bloc();
    await auth.stream.firstWhere((s) => s is AuthStorageUnavailable);
    storage.blockWrites = true;
    final failed = auth.stream.firstWhere((s) => s is AuthStorageUnavailable);
    auth.add(AuthRestore.reconnect());
    expect((await failed as AuthStorageUnavailable).canReconnect, isFalse);
    expect(storage.resets, 1);
    expect(await engine().restore(), alice);
  });

  test(
    'a confirmed reconnect only clears sessions and survives restart',
    () async {
      SharedPreferences.setMockInitialValues({
        'sessions-store': [bob.toJson()],
        'theme': 'dark',
      });
      orphanKey();
      final auth = bloc();
      await auth.stream.firstWhere((s) => s is AuthStorageUnavailable);
      expect((auth.state as AuthStorageUnavailable).canReconnect, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('sessions-store'), isTrue);
      expect(storage.resets, 0);
      final disconnected = auth.stream.firstWhere((s) => s is AuthDisconnected);
      auth.add(AuthRestore.reconnect());
      await disconnected;
      expect(persistence.isDisconnected, isTrue);
      expect(storage.resets, 1);
      expect(prefs.containsKey('sessions-store'), isFalse);
      expect(prefs.getString('theme'), 'dark');
      expect(await engine().restore(), isNull);
      await persistence.signIn(alice);
      expect(await engine().restore(), alice);
      expect(storage.resets, 1);
    },
  );

  test(
    'cold start, concurrent API calls and websocket share one renewal',
    () async {
      final old = _session('alice', token: _jwt(20));
      await persistence.signIn(old);
      final sent = <RequestOptions>[];
      final requests = <RequestOptions>[];
      refresh.httpClientAdapter = _Api((options) async {
        sent.add(options);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        return _rotated(options);
      });
      api.httpClientAdapter = _Api((request) {
        requests.add(request);
        return _reply(200);
      });
      final socket = WebsocketClient(
        session: old,
        authPersistence: persistence,
      );
      await Future.wait([
        persistence.refreshIfNeeded(),
        socket.renewSessionIfPossible(),
        for (int i = 0; i < 12; i++) api.get('/events'),
      ]);
      expect(sent.single.method, 'PATCH');
      expect(sent.single.uri.path, '/api/auth/refresh');
      expect(
        sent.single.data['requestId'],
        matches(RegExp(r'^[A-Za-z0-9_-]{43}$')),
      );
      expect(requests, hasLength(12));
      expect(
        requests.every(
          (o) => o.headers['Authorization'] == 'Bearer next-device-alice',
        ),
        isTrue,
      );
      expect(await engine().restore(), socket.session);
      expect(socket.session.requestId, isNull);
    },
  );

  test(
    'a late 401 uses the latest credentials without rotating again',
    () async {
      var renewals = 0;
      refresh.httpClientAdapter = _Api((o) {
        renewals++;
        return _rotated(o);
      });
      final sent = <String>[];
      api.httpClientAdapter = _Api((options) async {
        sent.add(options.headers['Authorization']);
        if (sent.length == 1) {
          await engine(background: true).renew(alice);
          return _reply(401);
        }
        return _reply(200);
      });
      await api.get('/events');
      expect(sent, ['Bearer alice', 'Bearer next-device-alice']);
      expect(renewals, 1);
    },
  );

  for (final status in [401, 403, 503]) {
    test('a resource returning $status after retry cannot sign out', () async {
      var count = 0;
      api.httpClientAdapter = _Api(
        (options) => _reply(++count == 1 ? 401 : status),
      );
      final payload = FormData.fromMap({
        'file': MultipartFile.fromBytes([1, 2], filename: 'test.jpg'),
      });
      await expectLater(
        api.post('/photos', data: payload),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            status,
          ),
        ),
      );
      expect(count, 2);
      expect((await engine().restore())?.token, 'next-device-alice');
    });
  }

  test(
    'timeout after rotation and restart reuse the saved request ID',
    () async {
      final ids = <String>[];
      refresh.httpClientAdapter = _Api((o) {
        ids.add(o.data['requestId']);
        if (ids.length == 1) {
          throw DioException(
            requestOptions: o,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return _rotated(o);
      });
      await expectLater(persistence.renew(alice), throwsA(isA<DioException>()));
      final restart = engine();
      expect((await restart.restore())?.requestId, ids.single);
      await restart.refreshIfNeeded();
      expect(ids, [ids.first, ids.first]);
      expect((await engine().restore())?.token, 'next-device-alice');
    },
  );

  test(
    'a failed final secure write is recoverable on the next launch',
    () async {
      refresh.httpClientAdapter = _Api((o) {
        storage.blockWrites = true;
        return _rotated(o);
      });
      await expectLater(
        persistence.renew(alice),
        throwsA(isA<PlatformException>()),
      );
      expect((await engine().restore())?.requestId, isNotNull);
      storage.blockWrites = false;
      refresh.httpClientAdapter = _Api(_rotated);
      await engine().refreshIfNeeded();
      expect((await engine().restore())?.token, 'next-device-alice');
    },
  );

  test('gateway errors, malformed replies and offline refresh preserve credentials', () async {
    final auth = bloc();
    await auth.stream.firstWhere((s) => s is AuthConnected);
    final router = AuthStream(auth);
    addTearDown(router.dispose);
    var redirects = 0;
    router.addListener(() => redirects++);
    for (final status in [403, 401, 502, 200]) {
      refresh.httpClientAdapter = _Api((_) => _reply(status, 'unexpected'));
      await expectLater(persistence.renew(alice), throwsA(anything));
      expect(await persistence.currentSession, alice);
      expect(auth.state, isA<AuthConnected>());
    }
    expect(redirects, 0);
  });

  test('an explicit revocation notifies the router once, no implicit account switch', () async {
    await persistence.signIn(bob);
    final auth = bloc();
    await auth.stream.firstWhere((s) => s is AuthConnected);
    final router = AuthStream(auth);
    addTearDown(router.dispose);
    var redirects = 0;
    router.addListener(() => redirects++);
    final disconnected = auth.stream.firstWhere((s) => s is AuthDisconnected);
    refresh.httpClientAdapter = _Api((_) => _reply(403, 'invalid_session'));
    await Future.wait(
      List.generate(
        5,
        (_) => expectLater(
          persistence.renew(bob),
          throwsA(isA<ExpiredSessionException>()),
        ),
      ),
    );
    await disconnected;
    expect(redirects, 1);
    expect(persistence.isDisconnected, isTrue);
    expect(await engine().restore(), isNull);
    expect(await persistence.sessions, [alice]);
  });

  test(
    'a secondary session renews in place and switches with fresh tokens',
    () async {
      await persistence.signIn(bob);
      final before = await persistence.sessions;
      await persistence.renew(alice);
      expect(await persistence.currentSession, bob);
      expect(
        (await persistence.select(before.last)).token,
        'next-device-alice',
      );
      expect((await engine().restore())?.token, 'next-device-alice');
    },
  );

  test(
    'a stale rejection by another engine cannot erase a rotated session',
    () async {
      final started = Completer<void>();
      final resume = Completer<void>();
      final ids = <String>[];
      refresh.httpClientAdapter = _Api((o) async {
        ids.add(o.data['requestId']);
        if (ids.length == 1) {
          started.complete();
          await resume.future;
          return _reply(403, 'invalid_session');
        }
        return _rotated(o);
      });
      final first = persistence.renew(alice);
      await started.future;
      final next = await engine(background: true).renew(alice);
      resume.complete();
      expect(await first, next);
      expect(ids.last, ids.first);
      expect(await persistence.currentSession, next);
    },
  );

  test('sign-out during renewal never restores the old account', () async {
    refresh.httpClientAdapter = _Api((o) async {
      await persistence.removeSession(alice);
      return _rotated(o);
    });
    await expectLater(
      persistence.renew(alice),
      throwsA(isA<ExpiredSessionException>()),
    );
    expect(await engine().restore(), isNull);
  });

  test('never send session credentials to a different origin', () async {
    var calls = 0;
    api.httpClientAdapter = _Api((_) {
      calls++;
      return _reply(200);
    });
    await expectLater(
      api.get('https://other.invalid/private'),
      throwsA(isA<DioException>()),
    );
    expect(calls, 0);
  });

  test('non-expiring tokens do not rotate on every foreground event', () async {
    final active = _session('alice', token: _jwt(600));
    await persistence.signIn(active);
    await persistence.refreshIfNeeded();
    await api.get('/events');
    expect(await engine().restore(), active);
  });

  test(
    'a 401 after an account switch never replays under the new account',
    () async {
      var calls = 0;
      api.httpClientAdapter = _Api((_) async {
        calls++;
        await persistence.signIn(bob);
        return _reply(401);
      });
      await expectLater(api.post('/events'), throwsA(isA<DioException>()));
      expect(calls, 1);
      expect(await engine().restore(), bob);
    },
  );

  test('profile can retry after a network error and keeps its identity across rotation', () async {
    final service = _FlakyProfiles();
    final repository = ProfileRepository(
      authPersistence: persistence,
      profileApi: service,
    );
    final sessions = AuthSessionRepository()..authSessionState = alice;
    final profiles = ProfileBloc(
      profileRepository: repository,
      authSessionRepository: sessions,
    );
    addTearDown(profiles.close);
    profiles.add(SubscribeToCurrentSessionChange());
    profiles.add(SubscribeToInvalidatedProfiles());
    await profiles.stream.firstWhere((s) => s.currentSession == alice);
    expect(profiles.currentProfile, isNull);
    await profiles.stream.firstWhere(
      (s) => s.profilesLoad.firstOrNull is ProfileLoadErrorEvent,
    );
    expect(
      (profiles.currentProfile as ProfileLoadErrorEvent).error,
      isA<DioException>(),
    );
    profiles.add(RetryProfileLoads());
    await profiles.stream.firstWhere((s) => s.profilesLoad.isEmpty);
    expect(profiles.currentProfile, isNull);
    await profiles.stream.firstWhere(
      (s) => s.profilesLoad.firstOrNull is ProfileLoadSuccessEvent,
    );
    final refreshed = await persistence.renew(alice);
    expect((await repository.getProfile(refreshed)).id, 7);
    expect(service.calls, 2);
    repository.invalidateCurrentProfile();
    await profiles.stream.firstWhere((s) => s.profilesLoad.isEmpty);
    expect(repository.profiles, isEmpty);
    expect(await persistence.currentSession, refreshed);
  });

  testWidgets(
    'protected navigation survives a service outage, then login removes the expired screen once',
    (tester) async {
      final auth = await tester.runAsync(() async {
        final auth = bloc();
        await auth.stream.firstWhere((s) => s is AuthConnected);
        return auth;
      });
      final notifier = AuthStream(auth!);
      addTearDown(notifier.dispose);
      final guard = AuthGuard(authPersistence: persistence);
      final router = RootStackRouter.build(
        routes: [
          NamedRouteDef(
            name: 'Home',
            path: '/',
            guards: [guard],
            builder: (_, _) => const Text('Accueil'),
          ),
          NamedRouteDef(
            name: 'Detail',
            path: '/detail',
            guards: [guard],
            builder: (_, _) => const Text('Sortie'),
          ),
          NamedRouteDef(
            name: LoginRoute.name,
            path: '/login',
            builder: (_, data) => TextButton(
              onPressed: () => data.argsAs<LoginRouteArgs>().onAuthSuccess(),
              child: const Text('Connexion'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router.config(reevaluateListenable: notifier),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Accueil'), findsOneWidget);
      unawaited(router.pushPath('/detail'));
      await tester.pumpAndSettle();
      expect(find.text('Sortie'), findsOneWidget);
      refresh.httpClientAdapter = _Api((_) => _reply(503));
      await tester.runAsync(
        () =>
            expectLater(persistence.renew(alice), throwsA(isA<DioException>())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sortie'), findsOneWidget);
      refresh.httpClientAdapter = _Api((_) => _reply(403, 'invalid_session'));
      await tester.runAsync(() async {
        final out = auth.stream.firstWhere((s) => s is AuthDisconnected);
        await expectLater(
          persistence.renew(alice),
          throwsA(isA<ExpiredSessionException>()),
        );
        await out;
      });
      await tester.pumpAndSettle();
      expect(find.text('Connexion'), findsOneWidget);
      await tester.runAsync(() => persistence.signIn(alice));
      await tester.tap(find.text('Connexion'));
      await tester.pumpAndSettle();
      expect(find.text('Sortie'), findsOneWidget);
      expect(router.stack.where((p) => p.name == LoginRoute.name), isEmpty);
    },
  );
}
