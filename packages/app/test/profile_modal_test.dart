import 'dart:async';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/profile/widgets/profile_page/profile_page.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/shared/widgets/hud/hud.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/notification/background/notification_nav_intent.dart';
import 'package:hollybike/notification/bloc/notification_bloc.dart';
import 'package:hollybike/notification/inbox_screen.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/profile/widgets/profile_banner/profile_banner.dart';
import 'package:hollybike/profile/widgets/profile_modal/profile_modal.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/bloc/theme_bloc.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';

AuthSession _session(String name) => AuthSession(
  host: 'https://club.example.invalid',
  email: '$name@example.invalid',
  deviceId: name,
  token: '',
  refreshToken: '',
);

final _current = _session('camille.martin');
final _other = _session('noemie');

Profile _profile(AuthSession session) {
  final active = session.key == _current.key;
  return Profile.fromJson({
    'id': active ? 12 : 14,
    'email': session.email,
    'username': active ? 'Camille' : 'Noémie',
    'scope': 'User',
    'status': 'Enabled',
    'last_login': '2026-09-10T12:00:00Z',
    'association': {
      'id': active ? 1 : 2,
      'name': active ? 'HollyBike' : 'Les Virages du Vercors',
      'status': 'Enabled',
    },
  });
}

class _Events extends Fake implements EventApi {
  @override
  Future<PaginatedList<MinimalEvent>> getEvents(
    String? requestType,
    int page,
    int eventsPerPage, {
    int? userId,
    int? sectionId,
    String? query,
  }) async => PaginatedList(
    page: page,
    totalPages: 1,
    perPage: eventsPerPage,
    totalItems: 0,
    items: [],
  );
}

class _Alerts extends Fake implements NotificationBloc {
  @override
  Stream<NotificationState> get stream => const Stream.empty();
}

class _Router extends Fake implements StackRouter {
  final routes = <PageRouteInfo>[];

  @override
  Future<T?> push<T extends Object?>(
    PageRouteInfo route, {
    OnNavigationFailure? onFailure,
  }) async {
    routes.add(route);
    return null;
  }
}

class _Profiles extends Fake implements ProfileRepository {
  int requests = 0;
  bool offline = false;
  @override
  Future<Profile> getProfile(
    AuthSession session, {
    bool isForce = false,
  }) async {
    requests++;
    if (offline) throw StateError('Hors ligne');
    return _profile(session);
  }
}

class _ProfileBloc extends Fake implements ProfileBloc {
  _ProfileBloc({required bool failed})
    : currentProfile = failed
          ? ProfileLoadErrorEvent(
              session: _current,
              error: StateError('Hors ligne'),
            )
          : ProfileLoadSuccessEvent(
              session: _current,
              profile: _profile(_current),
            );

  @override
  final ProfileLoadEvent currentProfile;
  @override
  ProfileState get state => ProfileState(
    profilesLoad: [currentProfile],
    usersLoad: const [],
    currentSession: _current,
  );
  @override
  Stream<ProfileState> get stream => const Stream.empty();
}

class _Persistence extends Fake implements AuthPersistence {
  _Persistence(this.multiple);
  final bool multiple;
  @override
  Future<List<AuthSession>> get sessions async => [
    if (multiple) _other,
    _current,
  ];
  @override
  Future<AuthSession?> get currentSession async => _current;
}

class _Auth extends Fake implements AuthBloc {
  final events = <AuthEvent>[];
  final changes = StreamController<AuthState>.broadcast();
  @override
  AuthState state = AuthConnected(authSession: _current);
  @override
  Stream<AuthState> get stream => changes.stream;
  @override
  void add(AuthEvent event) => events.add(event);
}

class _Journal extends OfflineLibrary {
  _Journal()
    : super(
        directory: () => throw UnimplementedError(),
        api: (_, [data]) => throw UnimplementedError(),
        session: _current.key,
        live: () async => false,
      ) {
    active = Recording(File('track.open'), {
      'name': 'Tour du lac',
      'personal': true,
    }, []);
  }

  final saving = Completer<bool>();
  int pauses = 0;
  @override
  Future<bool> rememberPause(Recording log) async => true;
  @override
  Future<bool> pauseRecording(Recording log) async {
    expect(log, same(active));
    pauses++;
    final saved = await saving.future;
    if (saved) active = null;
    return saved;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  final fuel = FuelPreferences('fuel.${_current.host}.12');
  late _Auth auth;
  late _Profiles profiles;
  late _Router router;

  Future<GlobalKey> open(
    WidgetTester t, {
    bool multiple = false,
    bool showProfile = false,
    bool failed = false,
    bool large = false,
    bool offline = false,
    DioClient? client,
    OfflineLibrary? ride,
  }) async {
    SharedPreferences.setMockInitialValues({});
    await fuel.save({'fuel': 'SP98', 'tank': 18});
    final theme = ThemeBloc(null);
    await theme.select(ThemeMode.dark);
    addTearDown(theme.close);
    auth = _Auth();
    addTearDown(auth.changes.close);
    profiles = _Profiles()..offline = offline;
    router = _Router();
    final active = _ProfileBloc(failed: failed);
    final user = _profile(_current);
    final key = GlobalKey();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = large ? const Size(320, 640) : const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold()));
    await t.runAsync(
      () => precacheImage(
        const AssetImage('assets/images/placeholder_profile_picture.jpg'),
        t.element(find.byType(Scaffold)),
      ),
    );
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: auth),
            if (showProfile)
              RepositoryProvider<EventRepository>(
                create: (_) => EventRepository(eventApi: _Events()),
              ),
            if (ride != null)
              ListenableProvider<OfflineLibrary?>.value(value: ride),
            BlocProvider<ThemeBloc>.value(value: theme),
            BlocProvider<ProfileBloc>.value(value: active),
            if (client != null) ...[
              RepositoryProvider<DioClient>.value(value: client),
              BlocProvider<NotificationBloc>.value(value: _Alerts()),
            ],
            RepositoryProvider<AuthPersistence>.value(
              value: _Persistence(multiple),
            ),
            RepositoryProvider<ProfileRepository>.value(value: profiles),
          ],
          child: BlocBuilder<ThemeBloc, ThemeMode>(
            builder: (_, mode) => MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: HollyTheme.light,
              darkTheme: HollyTheme.dark,
              themeMode: mode,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: const EdgeInsets.only(top: 36, bottom: 22),
                  textScaler: TextScaler.linear(large ? 1.8 : 1),
                ),
                child: StackRouterScope(
                  controller: router,
                  stateHash: 0,
                  child: child!,
                ),
              ),
              home: showProfile
                  ? Hud(
                      body: Builder(
                        builder: (context) => ProfilePage(
                          profileLoading: false,
                          profile: failed ? null : user.toMinimalUser(),
                          association: failed ? null : user.association,
                          email: failed ? null : user.email,
                          isMe: true,
                          onSettings: () => ProfileModal.show(context),
                        ),
                      ),
                    )
                  : Scaffold(
                      body: Builder(
                        builder: (context) => SingleChildScrollView(
                          child: ProfileBanner(
                            profile: user.toMinimalUser(),
                            association: user.association,
                            email: user.email,
                            canEdit: true,
                            onSettings: () => ProfileModal.show(context),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
    if (showProfile) {
      await t.pumpAndSettle();
      return key;
    }
    await t.tap(find.byIcon(Icons.settings_rounded));
    await t.pumpAndSettle();
    expect(find.text('Réglages et comptes'), findsOneWidget);
    expect(t.takeException(), isNull);
    return key;
  }

  Future<void> tap(WidgetTester t, Finder item) async {
    await t.ensureVisible(item);
    await t.pumpAndSettle();
    await t.tap(item);
    await t.pumpAndSettle();
  }

  testWidgets('Le profil donne accès au bouton de modification et au carnet', (
    t,
  ) async {
    final client = DioClient();
    addTearDown(client.dio.close);
    final key = await open(
      t,
      showProfile: true,
      client: client,
      multiple: true,
    );
    await capture(t, key, 'club-02-i00');
    await t.tap(find.byTooltip('Paramètres'));
    await t.pumpAndSettle();
    await capture(t, key, 'club-02-i05');
    await tap(t, find.byTooltip('Fermer'));
    expect(find.text('Mon espace moto').hitTestable(), findsOneWidget);
    final edit = find.text('Modifier le profil');
    expect(
      t
          .getRect(
            find.ancestor(of: edit, matching: find.byType(InkWell)).first,
          )
          .height,
      greaterThanOrEqualTo(48),
    );
    await tap(t, edit);
    expect(router.routes.single, isA<EditProfileRoute>());
  });

  testWidgets('Le profil reste lisible sur 320 px avec le texte agrandi', (
    t,
  ) async {
    final key = await open(t, showProfile: true, large: true);
    expect(t.takeException(), isNull);
    expect(find.byTooltip('Paramètres').hitTestable(), findsOneWidget);
    await capture(t, key, 'profil-etroit');
    await tap(t, find.text('Modifier le profil'));
    expect(router.routes.single, isA<EditProfileRoute>());
  });

  testWidgets('Changer de compte reste possible après un échec du profil', (
    t,
  ) async {
    final key = await open(
      t,
      showProfile: true,
      failed: true,
      multiple: true,
      offline: true,
    );
    expect(find.text('Réessayer').hitTestable(), findsOneWidget);
    await capture(t, key, 'profil-indisponible');
    await t.tap(find.text('Réglages et comptes'));
    await t.pumpAndSettle();
    expect(find.text('Modifier le profil'), findsNothing);
    expect(find.text(_current.email), findsOneWidget);
    await tap(t, find.text(_other.email));
    expect(
      (auth.events.single as AuthChangeCurrentSession).newCurrentSession.key,
      _other.key,
    );
  });

  testWidgets('Un seul compte conserve toutes les préférences', (t) async {
    final client = DioClient();
    addTearDown(client.dio.close);
    final key = await open(t, showProfile: true, client: client);
    await t.tap(find.byTooltip('Paramètres'));
    await t.pumpAndSettle();
    await capture(t, key, 'club-02-i01');
    expect(find.text('Mon adhésion').hitTestable(), findsOneWidget);
    expect(find.text('Changer de compte'), findsNothing);
  });

  testWidgets('Le profil reste accessible en paysage pendant le chargement', (
    t,
  ) async {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(540, 244);
    addTearDown(t.view.reset);
    for (final loading in [true, false]) {
      var taps = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: Hud(
            body: ProfilePage(
              profileLoading: loading,
              profile: null,
              association: null,
              isMe: true,
              onSettings: () => taps++,
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      final settings = loading
          ? find.byTooltip('Paramètres')
          : find.text('Réglages et comptes');
      await t.ensureVisible(settings);
      await t.pump();
      await t.tap(settings);
      expect(taps, 1);
    }
  });

  testWidgets('Un seul compte, thème et carburant de la session en cours', (
    t,
  ) async {
    final key = await open(t);
    expect(
      find.descendant(
        of: find.byType(ProfileModal),
        matching: find.text('Camille'),
      ),
      findsOneWidget,
    );
    await capture(t, key, 'menu-nuit');
    await tap(t, find.byIcon(Icons.light_mode_outlined));
    await capture(t, key, 'menu-jour');
    await fuel.save({'fuel': 'SP98', 'tank': 21, 'reserve': 3});
    await tap(t, find.text('SP98'));
    await capture(t, key, 'menu-carburant');
    await tap(t, find.widgetWithText(CheckedPopupMenuItem<String>, 'E10'));
    expect(await fuel.read(), {'fuel': 'E10', 'tank': 21, 'reserve': 3});
    expect(find.text('E10'), findsOneWidget);
    await tap(t, find.text('Système'));
    expect(
      t.element(find.byType(ProfileModal)).read<ThemeBloc>().state,
      ThemeMode.system,
    );
    await tap(t, find.byTooltip('Fermer'));
    expect(find.byType(ProfileModal), findsNothing);
  });

  testWidgets('Le premier compte enregistré peut être secondaire', (t) async {
    final key = await open(t, multiple: true);
    await capture(t, key, 'menu-comptes');
    expect(profiles.requests, 1);
    await tap(t, find.byIcon(Icons.light_mode_outlined));
    expect(profiles.requests, 1);
    final other = find.text('Noémie');
    await t.ensureVisible(other);
    await t.pumpAndSettle();
    await t.tap(other);
    await t.pump();
    await t.tap(other);
    await tap(t, find.text('SP98'));
    expect(find.text('E10'), findsNothing);
    expect(
      (auth.events.single as AuthChangeCurrentSession).newCurrentSession.key,
      _other.key,
    );
    auth.state = AuthFailure(
      message: 'Connexion refusée',
      authSession: _current,
    );
    auth.changes.add(auth.state);
    await t.pumpAndSettle();
    expect(find.byType(ProfileModal), findsOneWidget);
    expect(find.text('Connexion refusée'), findsOneWidget);
    await tap(t, other);
    expect(auth.events, hasLength(2));
    auth.state = AuthConnected(authSession: _other);
    auth.changes.add(auth.state);
    await t.pumpAndSettle();
    expect(find.byType(ProfileModal), findsNothing);
    expect(find.byType(ProfileBanner), findsOneWidget);
    expect(profiles.requests, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('Le menu se ferme avant de modifier ou ajouter un compte', (
    t,
  ) async {
    await open(t);
    await tap(t, find.byIcon(Icons.edit_outlined));
    expect(find.byType(ProfileModal), findsNothing);
    expect(router.routes.single, isA<EditProfileRoute>());
    await tap(t, find.byIcon(Icons.settings_rounded));
    await tap(t, find.text('Ajouter un compte'));
    expect(find.byType(ProfileModal), findsNothing);
    final login = router.routes.last as LoginRoute;
    expect(login.args!.canPop, isTrue);
    login.args!.onAuthSuccess();
    expect(router.routes, hasLength(2));
    expect(find.byType(ProfileBanner), findsOneWidget);
  });

  testWidgets('Les notifications du compte actif ne chargent qu’au toucher', (
    t,
  ) async {
    final client = DioClient();
    addTearDown(client.dio.close);
    final requests = <RequestOptions>[];
    client.addInterceptor(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: request,
              data: {
                'items': [
                  {
                    'id': 42,
                    'created': DateTime.now().millisecondsSinceEpoch,
                    'seen': true,
                    'notice': {
                      'title': 'Vercors',
                      'body': 'Bilan de la journée',
                      'event': 12,
                      'category': 'recap',
                    },
                  },
                ],
                'unread': 0,
                'through': 42,
                'push': false,
                'settings': <String, dynamic>{},
              },
            ),
          );
        },
      ),
    );
    await open(t, multiple: true, client: client);
    expect(requests, isEmpty);
    await tap(t, find.text('Notifications'));
    expect(find.byType(ProfileModal), findsNothing);
    expect(find.byType(InboxScreen), findsOneWidget);
    expect(requests.single.path, '/notifications/inbox');
    expect(requests.single.extra[AuthInterceptor.sessionKey], _current.key);
    final events = <NoticeDestination>[];
    final nav = NotificationNavIntent.stream.listen(events.add);
    addTearDown(nav.cancel);
    await tap(t, find.text('Souvenirs'));
    expect(events.single.event, 12);
    expect(events.single.target, NoticeTarget.photos);
    expect(events.single.opening?.owner, _current.key);
    expect(find.byType(InboxScreen), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(ProfileBanner), findsOneWidget);
  });

  testWidgets('Un compte reste accessible sans son profil en ligne', (t) async {
    await open(t, multiple: true, offline: true);
    await tap(t, find.text(_other.email));
    expect(
      (auth.events.single as AuthChangeCurrentSession).newCurrentSession.key,
      _other.key,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Changer de compte attend la sauvegarde, rester conserve le GPS',
    (t) async {
      final ride = _Journal();
      addTearDown(ride.dispose);
      final key = await open(t, multiple: true, ride: ride);
      await tap(t, find.text('Noémie'));
      expect(find.textContaining('Tour du lac'), findsOneWidget);
      await capture(t, key, 'pause-compte');
      await tap(t, find.text('Rester sur la balade'));
      expect(ride.pauses, 0);
      expect(auth.events, isEmpty);
      await tap(t, find.text('Noémie'));
      await t.tap(find.text('Mettre en pause et changer'));
      await t.pump(const Duration(milliseconds: 350));
      expect(ride.pauses, 1);
      expect(auth.events, isEmpty);
      ride.saving.complete(true);
      await t.pump();
      expect(
        (auth.events.single as AuthChangeCurrentSession).newCurrentSession.key,
        _other.key,
      );
    },
  );

  testWidgets(
    'Une bascule en échec offre une reprise volontaire de la balade',
    (t) async {
      final ride = _Journal();
      ride.active!.meta['personal'] = false;
      ride.active!.meta['event'] = 7;
      addTearDown(ride.dispose);
      await open(t, multiple: true, ride: ride);
      await tap(t, find.text('Noémie'));
      ride.saving.complete(true);
      await tap(t, find.text('Mettre en pause et changer'));
      auth.state = AuthFailure(
        message: 'Compte indisponible',
        authSession: _current,
      );
      auth.changes.add(auth.state);
      await t.pumpAndSettle();
      expect(find.text('Balade en pause'), findsOneWidget);
      expect(find.text('Retrouver ma balade'), findsOneWidget);
      await tap(t, find.text('Rester ici'));
      expect(ride.active, isNull);
      expect(auth.events, hasLength(1));
    },
  );

  testWidgets('Déconnexion bloquée si la sauvegarde de la balade échoue', (
    t,
  ) async {
    final ride = _Journal();
    addTearDown(ride.dispose);
    await open(t, multiple: true, ride: ride);
    await tap(t, find.text('Se déconnecter'));
    expect(find.textContaining('compte Camille'), findsOneWidget);
    ride.saving.complete(false);
    await tap(t, find.text('Mettre en pause et me déconnecter'));
    expect(ride.pauses, 1);
    expect(auth.events, isEmpty);
    expect(find.textContaining('Compte inchangé'), findsOneWidget);
  });

  testWidgets('Déconnexion ciblée uniquement après confirmation', (t) async {
    final key = await open(t, multiple: true);
    await tap(t, find.text('Se déconnecter'));
    await capture(t, key, 'menu-deconnexion');
    expect(
      find.textContaining('Vous continuerez avec ${_other.email}'),
      findsOneWidget,
    );
    expect(find.textContaining('compte Camille'), findsOneWidget);
    await tap(t, find.text('Annuler'));
    expect(auth.events, isEmpty);
    await tap(t, find.text('Se déconnecter'));
    await t.tap(find.text('Se déconnecter').last);
    await t.pump();
    expect(
      (auth.events.single as AuthSessionExpired).expiredSession.key,
      _current.key,
    );
    auth.state = const AuthDisconnected();
    auth.changes.add(auth.state);
    await t.pumpAndSettle();
    expect(find.byType(ProfileModal), findsNothing);
    expect(find.byType(ProfileBanner), findsOneWidget);
    expect(profiles.requests, 1);
  });

  testWidgets(
    'Quitter tous les comptes ne prévoit pas une bascule silencieuse',
    (t) async {
      await open(t, multiple: true);
      await tap(t, find.text('Se déconnecter'));
      await tap(t, find.text('Quitter tous les comptes'));
      expect(find.textContaining('Vous continuerez avec'), findsNothing);
      await tap(t, find.text('Se déconnecter').last);
      expect((auth.events.single as AuthSessionExpired).quitAll, isTrue);
    },
  );

  testWidgets('Le menu reste parcourable avec le texte agrandi sur 320 px', (
    t,
  ) async {
    final key = await open(t, multiple: true, large: true);
    await capture(t, key, 'menu-etroit');
    await t.ensureVisible(find.text('Carburant'));
    await t.pumpAndSettle();
    await capture(t, key, 'menu-etroit-prefs');
    for (final name in ['Noémie', 'Ajouter un compte', 'Se déconnecter']) {
      final item = find.text(name);
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      expect(item.hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    await capture(t, key, 'menu-etroit-bas');
    t.view.physicalSize = const Size(640, 320);
    await t.pumpAndSettle();
    await tap(t, find.text('Se déconnecter'));
    await capture(t, key, 'menu-paysage');
    await tap(t, find.text('Annuler'));
    expect(t.takeException(), isNull);
  });
}
