import 'dart:io';

import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/event/widgets/details/event_details_header.dart';
import 'package:hollybike/event/widgets/details/event_join_button.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/event/widgets/event_preview_card/event_preview_card.dart';

import '../visual_helpers.dart';

import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/offline/library.dart';
import 'package:provider/provider.dart' show ListenableProvider;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hollybike/notification/bloc/notification_bloc.dart'
    show NotificationBloc, NotificationState, NotificationInitial;

import '../poll_fixture.dart';

import 'package:dio/dio.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/http/downloader.dart';

import 'package:hollybike/theme/holly_theme.dart';

import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/home/home_card.dart';
import 'package:hollybike/event/bloc/events_bloc/events_event.dart';
import 'package:hollybike/event/bloc/events_bloc/user_events_bloc.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/event/screens/events_screen.dart';
import 'package:hollybike/event/widgets/add_event_button.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/widgets/events_list/events_sections_list.dart';
import 'package:hollybike/theme/widgets/ride_trail.dart';
import 'package:hollybike/theme/widgets/month_trail_painter.dart';
import 'package:hollybike/shared/utils/dates.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/search/bloc/search_bloc.dart';
import 'package:hollybike/search/bloc/search_state.dart';
import 'package:hollybike/search/screens/search_screen.dart';
import 'package:material_ui/material_ui.dart';

class _EventsApi extends Fake implements EventApi {
  EventDetails? details;

  @override
  Future<EventDetails> getEventDetails(int eventId) async {
    if (details == null || details!.event.id != eventId) {
      throw StateError('Connexion indisponible');
    }
    return details!;
  }

  List<MinimalEvent> future = [];
  List<MinimalEvent> archived = [];
  var participations = Completer<List<MinimalEvent>>();
  final pages = <int>[];
  Completer<List<MinimalEvent>>? next;

  @override
  Future<PaginatedList<MinimalEvent>> getEvents(
    String? requestType,
    int page,
    int eventsPerPage, {
    int? userId,
    int? sectionId,
    String? query,
  }) async {
    if (requestType == 'participating') pages.add(page);
    final items = switch (requestType) {
      'participating' => await (page == 0 ? participations : next!).future,
      'future' => future,
      'archived' => archived,
      _ => <MinimalEvent>[],
    };
    return PaginatedList(
      page: page,
      perPage: eventsPerPage,
      totalPages: requestType == 'participating' && next != null
          ? 2
          : (items.isEmpty ? 0 : 1),
      totalItems: items.length,
      items: items,
    );
  }
}

class _Offline extends OfflineLibrary {
  _Offline(PollAccount account)
    : super(
        api: (_, [payload]) => throw UnimplementedError(),
        directory: () => throw UnimplementedError(),
        live: () async => false,
        session: account.user!.key,
      );

  @override
  Future<void> get initialized => Future.value();

  void pauseRide() {
    recordings.add(
      Recording(File('gps-1.open'), {'event': 1, 'name': 'Lac'}, []),
    );
    ready = true;
    notifyListeners();
  }
}

class _Alerts extends Fake implements NotificationBloc {
  @override
  NotificationState get state => NotificationInitial();
  @override
  Stream<NotificationState> get stream => const Stream.empty();
}

class _Auth extends Fake implements AuthBloc {
  _Auth(this.state, [this.stream = const Stream.empty()]);
  @override
  AuthState state;
  @override
  final Stream<AuthState> stream;
}

class _Search extends Fake implements SearchBloc {
  @override
  SearchState get state => SearchInitial();
  @override
  Stream<SearchState> get stream => const Stream.empty();
}

class _Unavailable extends Fake implements ProfileRepository {
  int attempts = 0;
  @override
  Future<PaginatedList<MinimalUser>> searchProfiles(
    int? page,
    int size,
    String query,
  ) async {
    if (++attempts == 1) throw StateError('offline');
    return PaginatedList(
      page: 0,
      perPage: size,
      totalItems: 0,
      totalPages: 0,
      items: [],
    );
  }
}

class _Me extends Fake implements Profile {
  @override
  int get id => 17;
}

class _Profile extends Fake implements ProfileBloc {
  _Profile(ProfileState? profile) : state = profile ?? InitialProfileState();
  @override
  final ProfileState state;
  @override
  Stream<ProfileState> get stream => const Stream.empty();
  @override
  ProfileLoadEvent? get currentProfile => null;
}

class _Position extends Fake implements MyPositionBloc {
  @override
  MyPositionState get state => const MyPositionState();
  @override
  Stream<MyPositionState> get stream => const Stream.empty();
}

Future<TabController> _open(
  WidgetTester tester,
  _EventsApi api, {
  GlobalKey? boundary,
  Association? club,
  ThemeData? theme,
  DioClient? client,
  bool alerts = false,
  SearchBloc? search,
  ProfileState? profile,
  OfflineLibrary? library,
  AuthState session = const AuthInitial(),
  AuthBloc? auth,
}) async {
  final router = RootStackRouter.build(
    routes: [
      NamedRouteDef(
        name: 'EventsRoute',
        path: '/',
        builder: (context, _) => const EventsScreen().wrappedRoute(context),
      ),
      NamedRouteDef(
        name: EventDetailsRoute.name,
        path: '/event-details',
        builder: (_, data) {
          final args = data.argsAs<EventDetailsRouteArgs>();
          return Scaffold(
            body: Text(
              '${args.event?.id ?? args.notificationEventId} · ${args.landing.name}',
            ),
          );
        },
      ),
      NamedRouteDef(
        name: 'SearchRoute',
        path: '/search',
        builder: (_, _) => BlocProvider<SearchBloc>.value(
          value: search ?? _Search(),
          child: const SearchScreen(),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    RepositoryProvider(
      create: (_) => EventRepository(eventApi: api),
      child: MultiBlocProvider(
        providers: [
          if (alerts) BlocProvider<NotificationBloc>.value(value: _Alerts()),
          if (client != null)
            RepositoryProvider<DioClient>.value(value: client),
          BlocProvider<AuthBloc>.value(value: auth ?? _Auth(session)),
          BlocProvider<ProfileBloc>.value(value: _Profile(profile)),
          if (library != null)
            ListenableProvider<OfflineLibrary?>.value(value: library),
          BlocProvider<MyPositionBloc>.value(value: _Position()),
        ],
        child: RepaintBoundary(
          key: boundary,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: theme,
            builder: club == null
                ? null
                : (_, child) => ClubScope(club: club, child: child!),
            routerConfig: router.config(),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return tester.widget<TabBarView>(find.byType(TabBarView)).controller!;
}

Future<void> _finishTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  group('Aperçu des sorties', () {
    loadVisualFonts();
    const brandedClub = Association(
      id: 8,
      name: 'Les virées',
      status: 'Enabled',
      clubLabel: 'Le local',
      day: {'accent': '#8d4558', 'action': '#99563f'},
      night: {'accent': '#bb8f9b', 'action': '#c38e7c'},
      meetup: 'Le vendredi à 21 h au local',
    );

    testWidgets('Le club conserve son nom et son rendez-vous sur petit écran', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.reset);
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final api = _EventsApi()
        ..future = [
          MinimalEvent.empty().copyWith(
            id: 70,
            name: 'La forêt',
            startDate: DateTime(
              tomorrow.year,
              tomorrow.month,
              tomorrow.day,
              9,
              15,
            ),
          ),
        ];
      final key = GlobalKey();
      await _open(
        tester,
        api,
        boundary: key,
        club: brandedClub,
        theme: HollyTheme.forClub(Brightness.light, brandedClub),
        session: AuthConnected(authSession: PollAccount().user!),
      );
      await tester.runAsync(
        () =>
            precacheImage(api.future.single.imageProvider, key.currentContext!),
      );
      api.participations.complete([]);
      await _finishTransition(tester);
      expect(find.text('Les virées'), findsOneWidget);
      await tester.tap(find.text('Club'));
      await _finishTransition(tester);
      await _finishTransition(tester);
      expect(find.textContaining('09:15'), findsOneWidget);
      expect(find.text('Voir la sortie'), findsOneWidget);
      expect(find.text(brandedClub.meetup), findsOneWidget);
      await capture(tester, key, 'club-agenda');
      expect(find.byType(AddEventButton).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Un changement de club conserve les mêmes dates et boutons', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 730);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final event = MinimalEvent.empty().copyWith(
        name: 'Cap sur le lac',
        startDate: DateTime(2027, 5, 16, 9),
      );
      Future<void> show(Association? club) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: HollyTheme.forClub(Brightness.dark, club),
            home: ClubScope(
              club: club,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      EventDetailsHeader(
                        event: event,
                        animate: false,
                        uniqueKey: 'example',
                      ),
                      EventJoinButton(
                        isJoined: false,
                        canJoin: true,
                        onJoin: (_) {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await _finishTransition(tester);
      }

      await show(brandedClub);
      expect(find.text('16 mai 2027 · 09:00'), findsOneWidget);
      final join = find.byType(EventJoinButton);
      final size = tester.getSize(join);
      expect(find.text('Rejoindre'), findsOneWidget);
      expect(
        Theme.of(tester.element(join)).colorScheme.copper,
        HollyTheme.forClub(Brightness.dark, brandedClub).colorScheme.copper,
      );
      await show(
        const Association(id: 1, name: 'HollyBike', status: 'Enabled'),
      );
      expect(tester.getSize(join), size);
      expect(
        Theme.of(tester.element(join)).colorScheme.copper,
        HollyTheme.dark.colorScheme.copper,
      );
      expect(find.text('16 mai 2027 · 09:00'), findsOneWidget);
      expect(find.text('Rejoindre'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'La dernière sortie reste accessible avec la barre de reprise',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 690);
        addTearDown(tester.view.reset);
        final account = PollAccount();
        final library = _Offline(account)..pauseRide();
        addTearDown(library.dispose);
        final api = _EventsApi();
        await _open(
          tester,
          api,
          library: library,
          theme: HollyTheme.dark,
          session: AuthConnected(authSession: account.user!),
        );
        api.participations.complete([
          for (var id = 1; id <= 5; id++)
            MinimalEvent.empty().copyWith(
              id: id,
              name: 'Sortie $id',
              startDate: DateTime.now().add(Duration(days: id)),
              registration: EventRegistration.joined,
            ),
        ]);
        await _finishTransition(tester);
        await _finishTransition(tester);
        expect(find.text('Reprendre le GPS').hitTestable(), findsOneWidget);
        final controller = tester
            .widget<EventsSectionsList>(find.byType(EventsSectionsList))
            .controller!;
        for (var i = 0; i < 3; i++) {
          controller.jumpTo(controller.position.maxScrollExtent);
          await _finishTransition(tester);
        }
        final last = find.byKey(const ValueKey(5));
        expect(find.text('Sortie 5').hitTestable(), findsOneWidget);
        expect(find.text('Reprendre le trajet · Lac'), findsOneWidget);
        expect(
          tester.getBottomLeft(last).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(ResumeRideBar)).dy),
        );
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'Brouillon et inscription restent distincts, même sur petit écran',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 760);
        addTearDown(tester.view.reset);
        final event = MinimalEvent.empty().copyWith(
          id: 12,
          name: 'Lac',
          startDate: DateTime.now().add(const Duration(days: 1)),
        );
        Future<void> show(MinimalEvent item) async {
          await tester.pumpWidget(
            BlocProvider<MyPositionBloc>.value(
              value: _Position(),
              child: MaterialApp(
                theme: HollyTheme.dark,
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: EventPreviewCard(event: item, onTap: (_) {}),
                  ),
                ),
              ),
            ),
          );
        }

        await show(
          event.copyWith(
            status: EventStatusState.pending,
            registration: EventRegistration.joined,
          ),
        );
        expect(find.text('Brouillon'), findsOneWidget);
        expect(find.text('Inscrit'), findsOneWidget);
        expect(find.text('En attente'), findsNothing);
        await show(event.copyWith(registration: EventRegistration.waiting));
        expect(find.text('Liste d’attente'), findsOneWidget);
        expect(find.text('Inscrit'), findsNothing);
        await show(
          event.copyWith(
            registration: EventRegistration.offered,
            offerDeadline: DateTime.now()
                .add(const Duration(seconds: 5))
                .millisecondsSinceEpoch,
          ),
        );
        expect(find.text('Place à confirmer'), findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        expect(find.text('Place à confirmer'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );

    test(
      'Une réponse de la session précédente ne met pas à jour l’agenda',
      () async {
        final owner = PollAccount();
        final client = DioClient(authPersistence: owner);
        addTearDown(client.dio.close);
        final api = EventApi(
          client: client,
          downloader: Downloader(authPersistence: owner),
        );
        client.dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              owner.user = null;
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 200,
                  data: {
                    'page': 0,
                    'per_page': 10,
                    'total_data': 0,
                    'total_page': 0,
                    'data': [],
                  },
                ),
              );
            },
          ),
        );
        await expectLater(
          api.getEvents('participating', 0, 10),
          throwsA(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.cancel,
            ),
          ),
        );
      },
    );

    testWidgets(
      'Une actualisation manquée conserve les sorties et propose une reprise',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        final api = _EventsApi();
        final date = DateTime.now().add(const Duration(days: 3));
        final row = MinimalEvent.empty().copyWith(
          id: 83,
          name: 'La boucle du lac',
          startDate: DateTime(date.year, date.month, date.day, 9),
        );
        await _open(
          tester,
          api,
          boundary: key,
          theme: HollyTheme.forClub(Brightness.light, brandedClub),
        );
        api.participations.complete([row]);
        await _finishTransition(tester);
        final bloc = tester
            .element(find.byType(EventsSectionsList))
            .read<UserEventsBloc>();
        api.participations = Completer();
        bloc.add(RefreshUserEvents());
        await tester.pump();
        api.participations.completeError(Exception('offline'));
        await _finishTransition(tester);
        expect(find.text('La boucle du lac'), findsOneWidget);
        expect(find.text('Sorties non actualisées'), findsOneWidget);
        await capture(tester, key, 'agenda-actualiser');
        api.participations = Completer();
        await tester.tap(find.text('Réessayer'));
        await tester.pump();
        api.participations.complete([row.copyWith(name: 'Le tour du lac')]);
        await _finishTransition(tester);
        expect(api.pages, [0, 0, 0]);
        expect(find.text('Le tour du lac'), findsOneWidget);
        expect(find.text('Sorties non actualisées'), findsNothing);
      },
    );

    testWidgets(
      'La suite de l’agenda réessaie sa page uniquement sur demande',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(390, 844);
        addTearDown(t.view.reset);
        final key = GlobalKey();
        final api = _EventsApi()..next = Completer();
        final date = DateTime.now().add(const Duration(days: 3));
        final rows = [
          for (final (index, name) in [
            'Le lac des Fées',
            'La boucle des pins',
            'Bords du Rhône',
            'Cols et lacs',
            'La route des crêtes',
            'Pause au refuge',
          ].indexed)
            MinimalEvent.empty().copyWith(
              id: 100 + index,
              name: name,
              startDate: DateTime(date.year, date.month, date.day + index, 9),
            ),
        ];
        await _open(t, api, boundary: key, theme: HollyTheme.dark);
        api.participations.complete(rows);
        await _finishTransition(t);
        final context = t.element(find.byType(EventsSectionsList));
        await t.runAsync(() => precacheImage(rows.last.imageProvider, context));
        final list = t
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byType(EventsSectionsList),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position;
        list.jumpTo(list.maxScrollExtent);
        await _finishTransition(t);
        expect(api.pages, [0, 1]);
        api.next!.completeError(Exception('offline'));
        await _finishTransition(t);
        list.jumpTo(list.maxScrollExtent);
        await _finishTransition(t);
        expect(api.pages, [0, 1]);
        expect(find.text('Pause au refuge'), findsOneWidget);
        expect(find.text('Impossible de charger la suite'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await capture(t, key, 'agenda-suite');
        final position = list.pixels;
        api.next = Completer();
        await t.tap(find.text('Réessayer'));
        await t.pump();
        api.next!.complete([
          rows.last.copyWith(id: 106, name: 'Retour par la vallée'),
        ]);
        await _finishTransition(t);
        expect(api.pages, [0, 1, 1]);
        expect(list.pixels, greaterThan(position - 100));
        expect(find.text('Pause au refuge'), findsOneWidget);
        expect(find.text('Retour par la vallée'), findsOneWidget);
        expect(find.text('Réessayer'), findsNothing);
      },
    );

    testWidgets(
      'Un changement de compte ne réaffiche pas la liste du compte précédent',
      (t) async {
        final api = _EventsApi();
        final changes = StreamController<AuthState>.broadcast();
        addTearDown(changes.close);
        final user = PollAccount().user!;
        final auth = _Auth(AuthConnected(authSession: user), changes.stream);
        await _open(t, api, auth: auth, theme: HollyTheme.dark);
        api.participations.complete([
          MinimalEvent.empty().copyWith(name: 'Sortie du premier compte'),
        ]);
        await _finishTransition(t);
        expect(find.text('Sortie du premier compte'), findsOneWidget);
        api.participations = Completer();
        auth.state = AuthConnected(
          authSession: AuthSession(
            host: user.host,
            deviceId: user.deviceId,
            email: 'autre@example.invalid',
            token: '',
            refreshToken: '',
          ),
        );
        changes.add(auth.state);
        await _finishTransition(t);
        expect(find.text('Sortie du premier compte'), findsNothing);
        api.participations.completeError(Exception('offline'));
        await _finishTransition(t);
        expect(find.text('Sortie du premier compte'), findsNothing);
        expect(find.text('Sorties indisponibles'), findsOneWidget);
        expect(api.pages, [0, 0]);
      },
    );

    test('Une liste de profil ne vaut jamais inscription du lecteur', () async {
      final account = PollAccount();
      final client = DioClient(authPersistence: account);
      addTearDown(client.dio.close);
      final api = EventApi(
        client: client,
        downloader: Downloader(authPersistence: account),
      );
      final row = MinimalEvent.empty().toJson()
        ..['owner'] = MinimalUser.empty().toJson()
        ..remove('caller_registration');
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            final query = request.queryParameters;
            final personal =
                request.path.endsWith('/participating') &&
                !query.containsKey('participant_id');
            expect(query['include_waitlist'], personal ? 'true' : null);
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: {
                  'page': 0,
                  'per_page': 10,
                  'total_data': 1,
                  'total_page': 1,
                  'data': [row],
                },
              ),
            );
          },
        ),
      );
      Future<MinimalEvent> fetch({int? user}) async => (await api.getEvents(
        'participating',
        0,
        10,
        userId: user,
      )).items.single;
      expect((await fetch(user: 32)).registration, isNull);
      expect((await fetch()).registration, EventRegistration.joined);
      row['caller_registration'] = 'future_state';
      expect((await fetch()).registration, isNull);
      row['caller_registration'] = 'offered';
      row['offer_deadline'] = 123456;
      final offer = await fetch(user: 32);
      expect(offer.registration, EventRegistration.offered);
      expect(offer.offerDeadline, 123456);
      await api.getEvents('future', 0, 10);
    });

    test(
      'Une demande apparaît puis disparaît de mon agenda sans rechargement',
      () async {
        final item = MinimalEvent.empty().copyWith(id: 12);
        final api = _EventsApi()..future = [item];
        final repository = EventRepository(eventApi: api);
        final club = repository.futureStream.listen((_) {});
        addTearDown(club.cancel);
        final mine = StreamIterator(
          repository.userEventsStream(EventRepository.participatingStreamKey),
        );
        addTearDown(mine.cancel);
        expect(await mine.moveNext(), isTrue);
        expect(mine.current.value, isEmpty);
        await repository.refreshEvents('future');
        repository.updateRegistration(12, EventRegistration.waiting);
        expect(await mine.moveNext(), isTrue);
        expect(
          mine.current.value.single.registration,
          EventRegistration.waiting,
        );
        repository.updateRegistration(
          12,
          EventRegistration.offered,
          offerDeadline: 123,
        );
        expect(await mine.moveNext(), isTrue);
        expect(mine.current.value.single.offerDeadline, 123);
        repository.updateRegistration(12, null);
        expect(await mine.moveNext(), isTrue);
        expect(mine.current.value, isEmpty);
      },
    );

    test(
      'Une place confirmée ou retirée met à jour la page déjà chargée',
      () async {
        final item = MinimalEvent.empty().copyWith(
          id: 12,
          registration: EventRegistration.waiting,
        );
        final api = _EventsApi()
          ..future = [item, MinimalEvent.empty().copyWith(id: 13)];
        final repository = EventRepository(eventApi: api);
        final page = StreamIterator(repository.futureStream);
        addTearDown(page.cancel);
        // Observe the same subscription as the list, including its initial
        // seed and the response to the first refresh.
        expect(await page.moveNext(), isTrue);
        expect(page.current.value, isEmpty);
        await repository.refreshEvents('future');
        expect(await page.moveNext(), isTrue);
        expect(
          page.current.value.first.registration,
          EventRegistration.waiting,
        );
        repository.updateRegistration(
          12,
          EventRegistration.offered,
          offerDeadline: 45,
        );
        expect(await page.moveNext(), isTrue);
        var items = page.current.value;
        expect(items.first.offerDeadline, 45);
        expect(items.first.registration, EventRegistration.offered);
        repository.updateRegistration(12, EventRegistration.joined);
        expect(await page.moveNext(), isTrue);
        items = page.current.value;
        expect(items.first.registration, EventRegistration.joined);
        expect(items.first.offerDeadline, isNull);
        repository.updateRegistration(12, null);
        expect(await page.moveNext(), isTrue);
        items = page.current.value;
        expect(items.first.registration, isNull);
        expect(items.last, api.future.last);
      },
    );

    testWidgets('La cloche synchronise le badge et ouvre le centre', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.reset);
      final account = PollAccount();
      final club = PollClub();
      final client = DioClient(authPersistence: account);
      addTearDown(client.dio.close);
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            final polls = request.path == '/ride-polls';
            if (!polls) expect(request.path, '/notifications/inbox');
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: polls
                    ? await club.load()
                    : <String, dynamic>{
                        'items': [],
                        'through': 2,
                        'unread': request.queryParameters['summary'] == true
                            ? 2
                            : 0,
                        'push': false,
                        'settings': <String, dynamic>{},
                      },
              ),
            );
          },
        ),
      );
      final api = _EventsApi();
      final library = _Offline(account);
      addTearDown(library.dispose);
      final key = GlobalKey();
      await _open(
        tester,
        api,
        library: library,
        alerts: true,
        client: client,
        boundary: key,
        theme: HollyTheme.dark,
        session: AuthConnected(authSession: account.user!),
      );
      api.participations.complete([]);
      await _finishTransition(tester);
      await _finishTransition(tester);
      final bell = find.byTooltip('Notifications · 2 à lire');
      final before = tester.getCenter(bell);
      expect(find.byTooltip('Sorties hors connexion'), findsNothing);
      library.pauseRide();
      await _finishTransition(tester);
      expect(tester.getCenter(bell), before);
      expect(
        tester.getCenter(find.byTooltip('Sorties hors connexion')).dx,
        lessThan(before.dx),
      );
      expect(find.byType(AddEventButton).hitTestable(), findsOneWidget);
      await capture(tester, key, 'bell');
      tester.view.physicalSize = const Size(393, 820);
      await _finishTransition(tester);
      expect(find.text('Créer').hitTestable(), findsOneWidget);
      expect(
        tester.getCenter(find.text('Créer')).dy,
        tester.getCenter(bell).dy,
      );
      await capture(tester, key, 'agenda-creer-cloche');
      await tester.tap(find.byTooltip('Notifications · 2 à lire'));
      await _finishTransition(tester);
      expect(find.text('Rien pour le moment'), findsOneWidget);
      await tester.tap(find.byTooltip('Réglages des alertes'));
      await _finishTransition(tester);
      expect(find.textContaining('Ce serveur propose'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets(
      'Pas de sortie → sondage du club → ouvrir le brouillon retenu',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 860);
        addTearDown(tester.view.reset);
        final account = PollAccount();
        final club = PollClub();
        final client = DioClient(authPersistence: account);
        addTearDown(client.dio.close);
        client.dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) async {
              final listing = request.path == '/ride-polls';
              if (!listing) {
                expect(request.path, '/ride-polls/11');
                await club.request(11, request.data);
              }
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 200,
                  data: listing ? await club.load() : club.payload,
                ),
              );
            },
          ),
        );
        final api = _EventsApi();
        final base = EventDetails.empty();
        api.details = base.copyWith(event: base.event.copyWith(id: 51));
        final key = GlobalKey();
        await _open(
          tester,
          api,
          client: client,
          boundary: key,
          theme: HollyTheme.dark,
          session: AuthConnected(authSession: account.user!),
        );
        api.participations.complete([]);
        await _finishTransition(tester);
        await tester.tap(find.text('Découvrir les sorties'));
        await _finishTransition(tester);
        await _finishTransition(tester);
        expect(find.text('1 en attente de réponse'), findsOneWidget);
        await capture(tester, key, 'poll-entry');
        for (final label in [
          'Sondages du club',
          'La traversée des Bauges',
          'Créer la sortie',
          'Créer le brouillon',
        ]) {
          final target = find.text(label);
          await tester.ensureVisible(target);
          await _finishTransition(tester);
          await tester.tap(target);
          await _finishTransition(tester);
        }
        await _finishTransition(tester);
        expect(club.selected, 0);
        expect(find.text('51 · info'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('Recherche en panne → garage → carnet → sortie du club', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final account = PollAccount();
      final session = account.user!;
      final client = DioClient(authPersistence: account);
      addTearDown(client.dio.close);
      final calls = <String>[];
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            calls.add(request.path);
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: request.path == '/rider'
                    ? {
                        'owner': 17,
                        'companions': 9,
                        'bikes': <Map<String, dynamic>>[],
                        'records': [
                          {
                            'id': 42,
                            'event': 51,
                            'meters': 85220,
                            'title': 'Le col du Granier',
                            'date': DateTime(
                              2026,
                              6,
                              18,
                            ).millisecondsSinceEpoch,
                          },
                        ],
                      }
                    : <dynamic>[],
              ),
            );
          },
        ),
      );
      final base = EventDetails.empty();
      final api = _EventsApi()
        ..details = base.copyWith(event: base.event.copyWith(id: 51));
      final search = SearchBloc(
        eventRepository: EventRepository(eventApi: api),
        profileRepository: _Unavailable(),
      );
      addTearDown(search.close);
      final library = _Offline(account)..ready = true;
      addTearDown(library.dispose);
      final profile = ProfileLoadSuccessEvent(session: session, profile: _Me());
      final key = GlobalKey();
      await _open(
        tester,
        api,
        boundary: key,
        theme: HollyTheme.dark,
        search: search,
        client: client,
        library: library,
        session: AuthConnected(authSession: session),
        profile: ProfileState(
          profilesLoad: [profile],
          usersLoad: const [],
          currentSession: session,
        ),
      );
      api.participations.complete([]);
      await _finishTransition(tester);
      await _finishTransition(tester);
      expect(find.text('Partir rouler'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Explorer'));
      await _finishTransition(tester);
      await capture(tester, key, 'recherche-complete');
      final input = find.byType(TextFormField);
      await tester.enterText(input, 'RÉVISION moto');
      await _finishTransition(tester);
      expect(find.text('Profils indisponibles'), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);
      expect(find.text('Garage et entretien'), findsOneWidget);
      expect(find.text('Carnet de route'), findsNothing);
      expect(find.text('Aucun résultat'), findsNothing);
      await capture(tester, key, 'recherche-locale');
      await tester.tap(find.text('Réessayer'));
      await _finishTransition(tester);
      expect(find.text('Profils indisponibles'), findsNothing);
      expect(find.text('Garage et entretien'), findsOneWidget);
      expect(find.text('RÉVISION moto'), findsOneWidget);
      await tester.tap(find.text('Garage et entretien'));
      await _finishTransition(tester);
      await _finishTransition(tester);
      expect(find.text('Votre première moto'), findsOneWidget);
      expect(calls, isNot(contains('/rider/outlines')));
      await tester.tap(find.byType(Tab).first);
      await _finishTransition(tester);
      await _finishTransition(tester);
      expect(calls, contains('/rider/outlines'));
      await tester.scrollUntilVisible(
        find.text('Le col du Granier'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await _finishTransition(tester);
      await tester.tap(find.text('Le col du Granier'));
      await _finishTransition(tester);
      await tester.tap(find.text('Ouvrir la sortie du club'));
      await _finishTransition(tester);
      await _finishTransition(tester);
      expect(find.text('51 · info'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _finishTransition(tester);
      expect(find.text('Le col du Granier'), findsOneWidget);
    });

    final demo = MinimalEvent.empty().copyWith(
      id: 16,
      name: 'Café d’hiver à Montmélian',
      startDate: DateTime.now().add(const Duration(days: 2)),
      participantsCount: 9,
      distance: 124500,
    );
    for (final (registration, label, landing) in [
      (EventRegistration.waiting, 'Consulter ma position sur la liste', 'info'),
      (EventRegistration.offered, 'Confirmer ma place', 'registration'),
    ]) {
      testWidgets('Accueil → $label', (tester) async {
        final api = _EventsApi();
        await _open(tester, api);
        api.participations.complete([
          demo.copyWith(
            registration: registration,
            offerDeadline: registration == EventRegistration.offered
                ? DateTime.now()
                      .add(const Duration(minutes: 5))
                      .millisecondsSinceEpoch
                : null,
          ),
        ]);
        await _finishTransition(tester);
        expect(find.text('Préparer mon départ'), findsNothing);
        expect(find.text(label).hitTestable(), findsOneWidget);
        await tester.tap(find.text(label));
        await _finishTransition(tester);
        expect(find.text('16 · $landing'), findsOneWidget);
      });
    }

    testWidgets('Sans sortie prévue, une balade personnelle passe en tête', (
      tester,
    ) async {
      final account = PollAccount();
      final library = _Offline(account)..ready = true;
      addTearDown(library.dispose);
      final api = _EventsApi();
      await _open(
        tester,
        api,
        library: library,
        session: AuthConnected(authSession: account.user!),
      );
      api.participations.complete([
        demo.copyWith(
          status: EventStatusState.finished,
          startDate: DateTime.now().subtract(const Duration(days: 12)),
        ),
      ]);
      await _finishTransition(tester);
      expect(find.text('Partir rouler').hitTestable(), findsOneWidget);
      expect(find.text('Découvrir les sorties'), findsNothing);
    });

    for (final offline in [true, false]) {
      testWidgets(
        'Finaliser le trajet sans sortie prévue · hors ligne $offline',
        (tester) async {
          final account = PollAccount();
          final library = _Offline(account)..ready = true;
          library.recordings.add(
            Recording(File('gps-1.ready'), {'event': 1, 'name': 'Lac'}, []),
          );
          addTearDown(library.dispose);
          final api = _EventsApi();
          await _open(
            tester,
            api,
            library: library,
            session: AuthConnected(authSession: account.user!),
          );
          if (offline) {
            api.participations.completeError(Exception('offline'));
          } else {
            api.participations.complete([]);
          }
          await _finishTransition(tester);
          expect(find.text('Découvrir les sorties'), findsNothing);
          await tester.tap(find.text('Finaliser l’enregistrement'));
          await _finishTransition(tester);
          expect(find.text('Reprendre l’envoi'), findsOneWidget);
        },
      );
    }

    for (final (action, landing) in [
      (HomeAction.ride, 'ride'),
      (HomeAction.map, 'map'),
      (HomeAction.details, 'info'),
    ]) {
      testWidgets(
        'Accueil → $landing, une seule fiche pour la sortie en cours',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 844);
          addTearDown(tester.view.reset);
          final api = _EventsApi();
          final key = GlobalKey();
          final trip = demo.copyWith(
            id: 47,
            name: 'La boucle des Bauges',
            status: EventStatusState.now,
            startDate: DateTime.now().subtract(const Duration(minutes: 50)),
          );
          if (action != HomeAction.details) {
            final empty = EventDetails.empty();
            api.details = empty.copyWith(
              event: empty.event.copyWith(
                id: trip.id,
                name: trip.name,
                status: trip.status,
                startDate: trip.startDate,
              ),
              callerParticipation: EventCallerParticipation(
                userId: 1,
                isImagesPublic: false,
                role: EventRole.member,
                joinedDateTime: trip.startDate,
                journey: null,
                hasRecordedPositions: false,
              ),
              currentJourney: MinimalJourney.fromJson({
                'id': 7,
                'file': 'https://test.invalid/bauges.gpx',
              }),
            );
          }
          await _open(tester, api, boundary: key, theme: HollyTheme.dark);
          api.participations.complete([
            trip,
            demo,
            for (var i = 3; i < 7; i++)
              demo.copyWith(
                id: 20 + i,
                name: 'Sortie $i',
                startDate: DateTime.now().add(Duration(days: 7 * i)),
              ),
          ]);
          await _finishTransition(tester);
          await tester.pump(const Duration(seconds: 3));
          expect(find.text(trip.name), findsOneWidget);
          if (action == HomeAction.ride) {
            await capture(tester, key, 'sorties-ride');
            final scroll = tester
                .state<ScrollableState>(
                  find
                      .descendant(
                        of: find.byType(EventsSectionsList),
                        matching: find.byType(Scrollable),
                      )
                      .first,
                )
                .position;
            final trail = find.byType(RideTrail);
            double trailOpacity() => tester
                .widgetList<Opacity>(
                  find.ancestor(of: trail, matching: find.byType(Opacity)),
                )
                .first
                .opacity;
            expect(trailOpacity(), 0);
            scroll.jumpTo(480);
            await _finishTransition(tester);
            expect(trailOpacity(), 1);
            await capture(tester, key, 'sorties-pinned');
            scroll.jumpTo(0);
            await _finishTransition(tester);
          }
          await tester.tap(find.byKey(ValueKey(action)));
          await _finishTransition(tester);
          expect(find.text('47 · $landing'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
    for (final reduced in [false, true]) {
      testWidgets(
        'Tracé continu de décembre à janvier · mouvement réduit $reduced',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 812);
          addTearDown(tester.view.reset);
          final scroll = ScrollController();
          addTearDown(scroll.dispose);
          final year = DateTime.now().year + 1;
          final months = [12, 12, 13, 13, 14, 15, 16, 17];
          final key = GlobalKey();
          final pages = ValueNotifier(1);
          addTearDown(pages.dispose);
          final events = [
            for (final (id, m) in months.indexed)
              demo.copyWith(id: id, startDate: DateTime(year, m, id + 1)),
          ];
          await tester.pumpWidget(
            MaterialApp(
              theme: HollyTheme.dark,
              home: MediaQuery(
                data: MediaQueryData(
                  size: const Size(390, 812),
                  disableAnimations: reduced,
                ),
                child: Scaffold(
                  body: RepaintBoundary(
                    key: key,
                    child: BlocProvider<MyPositionBloc>.value(
                      value: _Position(),
                      child: ValueListenableBuilder(
                        valueListenable: pages,
                        builder: (context, count, _) => EventsSectionsList(
                          controller: scroll,
                          hasMore: false,
                          events: [
                            ...events,
                            if (count > 1)
                              for (var i = 0; i < 6; i++)
                                demo.copyWith(
                                  id: 20 + i,
                                  startDate: DateTime(year, 20, 1 + i),
                                ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final art = find.byType(RideTrail);
          final origin = tester.getCenter(art).dy;
          Finder title(int m) =>
              find.text(getMonthWithDistantYear(DateTime(year, m)));
          final january = tester.getCenter(title(13)).dy - origin;
          MonthTrailPainter painter() =>
              tester
                      .widget<CustomPaint>(
                        find.descendant(
                          of: art,
                          matching: find.byType(CustomPaint),
                        ),
                      )
                      .painter!
                  as MonthTrailPainter;

          Future<void> jump(double offset, int month, String name) async {
            scroll.jumpTo(offset);
            await tester.pumpAndSettle();
            expect(art, findsOneWidget);
            expect(tester.widget<RideTrail>(art).month, month);
            expect(tester.getCenter(art).dy, closeTo(origin, .1));
            expect(painter().distance.value, closeTo(offset, .1));
            expect(painter().reveal.value, 1);
            if (!reduced) await capture(tester, key, 'mois-$name');
          }

          await jump(80, 12, 'decembre');
          expect(title(13), findsOneWidget);
          expect(painter().blend, 0);
          await jump(january - 56, 12, 'fondu');
          final mix = painter().blend;
          expect(mix, reduced ? 0 : closeTo(.5, .01));
          await jump(january, 1, 'janvier');
          expect(title(13), findsOneWidget);
          expect(tester.getCenter(title(13)).dy, closeTo(origin, 1));
          expect(painter().blend, 0);
          await jump(january + 110, 1, 'janvier-suite');
          expect(title(14), findsOneWidget);
          pages.value++;
          await tester.pump();
          expect(tester.widget<RideTrail>(art).month, 1);
          await tester.pumpAndSettle();
          await jump(scroll.position.maxScrollExtent, 8, 'aout');
          await jump(january - 56, 12, 'retour');
          expect(painter().blend, mix);
          await jump(0, 12, 'depart');
        },
      );
    }
    exerciseGlobalTabs(
      [demo],
      [
        demo.copyWith(
          id: 8,
          name: 'Roselend et Iseran • La grande traversée',
          status: EventStatusState.finished,
          startDate: DateTime(2026, 8, 8),
        ),
      ],
    );
    for (final mode in ['day', 'night']) {
      testWidgets('Liste sur téléphone $mode', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        final api = _EventsApi();
        await _open(
          tester,
          api,
          boundary: key,
          theme: mode == "day" ? HollyTheme.light : HollyTheme.dark,
        );
        final rides = [
          for (final (index, name) in [
            'Boucle du lac d’Annecy',
            'Les cols du Vercors',
            'Balade en Chartreuse',
          ].indexed)
            MinimalEvent.empty().copyWith(
              id: index + 1,
              name: name,
              startDate: DateTime.now().add(Duration(days: 7 * (index + 1))),
              participantsCount: 12 - index,
              distance: 124000,
              budget: index == 0 ? 12350 : null,
            ),
        ];
        await tester.runAsync(() async {
          for (final ride in rides) {
            await precacheImage(ride.imageProvider, key.currentContext!);
          }
        });
        api.participations.complete(rides);
        await _finishTransition(tester);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('Boucle du lac d’Annecy'), findsOneWidget);
        expect(find.text('124 km'), findsWidgets);
        await capture(tester, key, 'sorties-390-$mode');
        tester.view.physicalSize = const Size(320, 800);
        tester.platformDispatcher.textScaleFactorTestValue = 1.35;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _finishTransition(tester);
        await capture(tester, key, 'sorties-320-$mode');
        await tester.tap(find.byType(Tab).at(1));
        await _finishTransition(tester);
        expect(find.text('Aucune sortie à venir'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 750));
        await capture(tester, key, 'vide-320-$mode');
      });
    }
  });

  testWidgets(
    'Sorties → recherche → sorties conserve l’onglet et son contrôleur',
    (tester) async {
      final api = _EventsApi();
      final tabs = await _open(tester, api);
      api.participations.complete([]);
      await _finishTransition(tester);
      await tester.tap(find.text('Mes sorties'));
      await _finishTransition(tester);
      expect(tabs.index, EventListTab.user.index);
      await tester.tap(find.bySemanticsLabel('Explorer'));
      await _finishTransition(tester);
      expect(find.byType(SearchScreen), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Sorties'));
      await _finishTransition(tester);
      final restored = tester
          .widget<TabBarView>(find.byType(TabBarView))
          .controller;
      expect(restored, same(tabs));
      expect(restored!.index, EventListTab.user.index);
    },
  );

  testWidgets('Le nouveau membre ouvre le club depuis la carte de découverte', (
    tester,
  ) async {
    final api = _EventsApi();
    final tabs = await _open(tester, api);
    expect(tabs.index, EventListTab.user.index);
    api.participations.complete([]);
    await _finishTransition(tester);
    expect(tabs.index, EventListTab.user.index);
    expect(find.text('Découvrir les sorties').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Découvrir les sorties'));
    await _finishTransition(tester);
    expect(tabs.index, EventListTab.future.index);
    expect(find.text('Aucune sortie à venir'), findsOneWidget);

    await tester.tap(find.text('Mes sorties'));
    await _finishTransition(tester);
    final repository = tester
        .element(find.byType(EventsScreen))
        .read<EventRepository>();
    await repository.refreshEvents('participating');
    await _finishTransition(tester);
    expect(tabs.index, EventListTab.user.index);
    await tester.tap(find.text('Découvrir les sorties'));
    await _finishTransition(tester);
    expect(tabs.index, EventListTab.future.index);
  });

  testWidgets('memberships keep the personal tab selected', (tester) async {
    final api = _EventsApi();
    final tabs = await _open(tester, api);
    api.participations.complete([
      MinimalEvent.empty().copyWith(name: 'Annecy'),
    ]);
    await _finishTransition(tester);
    expect(tabs.index, EventListTab.user.index);
    expect(find.text('Annecy'), findsOneWidget);
  });

  testWidgets('a failed request stays on the personal tab', (tester) async {
    final api = _EventsApi();
    final tabs = await _open(tester, api);
    api.participations.completeError(Exception('offline'));
    await _finishTransition(tester);
    expect(tabs.index, EventListTab.user.index);
    expect(find.text('Sorties indisponibles'), findsOneWidget);
    api.participations = Completer<List<MinimalEvent>>();
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    api.participations.complete([
      MinimalEvent.empty().copyWith(name: 'Tour du lac'),
    ]);
    await _finishTransition(tester);
    await _finishTransition(tester);
    expect(find.text('Tour du lac'), findsOneWidget);
    expect(tabs.index, EventListTab.user.index);
  });

  testWidgets('a late empty response respects manual navigation', (
    tester,
  ) async {
    final api = _EventsApi();
    final tabs = await _open(tester, api);
    await tester.tap(find.text('Archives'));
    await _finishTransition(tester);
    api.participations.complete([]);
    await _finishTransition(tester);
    expect(tabs.index, EventListTab.archived.index);
  });

  for (final reduced in [false, true]) {
    testWidgets('Create returns from Archives with reduced motion = $reduced', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(393, 820);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(tester.view.reset);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final key = GlobalKey();
      final api = _EventsApi();
      await _open(tester, api, boundary: key, theme: HollyTheme.dark);
      api.participations.complete([]);
      await _finishTransition(tester);
      final create = find.byType(AddEventButton);
      expect(find.text('Créer'), findsOneWidget);
      expect(find.bySemanticsLabel('Créer une sortie'), findsOneWidget);
      final title = tester.getTopLeft(find.text('Agenda'));
      await capture(tester, key, 'agenda-creer');

      await tester.tap(find.text('Archives'));
      await _finishTransition(tester);
      expect(create, findsNothing);
      expect(tester.getTopLeft(find.text('Agenda')), title);

      await tester.tap(find.text('Club'));
      await tester.pump();
      for (var i = 0; i < 10 && create.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 25));
      }
      expect(create, findsOneWidget);
      final reveal = find.ancestor(
        of: create,
        matching: find.byType(ContentReveal),
      );
      final fade = find.descendant(
        of: reveal,
        matching: find.byType(FadeTransition),
      );
      double opacity() => tester.widget<FadeTransition>(fade).opacity.value;
      if (reduced) {
        expect(opacity(), 1);
      } else {
        expect(opacity(), lessThan(1));
        await tester.pump(const Duration(milliseconds: 90));
        expect(opacity(), inExclusiveRange(0, 1));
      }
      await _finishTransition(tester);
      expect(opacity(), 1);
      expect(create.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(find.text('Agenda')), title);
      expect(tester.takeException(), isNull);
    });
  }
}

void exerciseGlobalTabs(
  List<MinimalEvent> future,
  List<MinimalEvent> archived, {
  Future<void> Function(WidgetTester)? prepare,
}) {
  for (final (width, scale, dark) in [
    (390, 1.0, false),
    (360, 1.0, true),
    (320, 2.0, true),
  ]) {
    testWidgets('Sorties à venir et archivées · $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 812);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await prepare?.call(tester);
      final key = GlobalKey();
      final api = _EventsApi()
        ..future = future
        ..archived = archived;
      final tabs = await _open(
        tester,
        api,
        boundary: key,
        theme: dark ? HollyTheme.dark : HollyTheme.light,
      );
      api.participations.complete([]);
      await _finishTransition(tester);
      await tester.ensureVisible(find.text('Découvrir les sorties'));
      await tester.tap(find.text('Découvrir les sorties'));
      await _finishTransition(tester);
      expect(tabs.index, EventListTab.future.index);
      expect(find.text(future.first.name), findsOneWidget);
      for (final label in ['Mes sorties', 'Club', 'Archives']) {
        final tab = find.descendant(
          of: find.byType(Tab),
          matching: find.text(label),
        );
        expect(tab.hitTestable(), findsOneWidget);
      }
      await capture(tester, key, 'accueil-$width');
      final source = find.byType(Tab).at(1);
      final destination = find.byType(Tab).last;
      final initial = tester.getSize(source).width;
      final archiveWidth = tester.getSize(destination).width;
      await tester.tap(destination);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      await capture(tester, key, 'nav-$width-75');
      final outgoing = tester.getSize(source).width;
      final incoming = tester.getSize(destination).width;
      await tester.pump(const Duration(milliseconds: 75));
      await capture(tester, key, 'nav-$width-150');
      await _finishTransition(tester);
      expect(outgoing, closeTo(initial, .01));
      expect(incoming, closeTo(archiveWidth, .01));
      expect(tabs.index, EventListTab.archived.index);
      expect(find.text(archived.first.name), findsOneWidget);
      await capture(tester, key, 'archives-$width');

      // Pull back towards the middle, then release before the page changes.
      final gesture = await tester.startGesture(Offset(40, 320));
      await gesture.moveBy(const Offset(32, 0));
      await tester.pump();
      await gesture.moveBy(Offset(width * .32, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await capture(tester, key, 'drag-$width');
      expect(tester.getSize(source).width, closeTo(initial, .01));
      await gesture.moveBy(Offset(-width * .32, 0));
      await tester.pump();
      await gesture.up();
      await _finishTransition(tester);
      expect(tabs.index, EventListTab.archived.index);
      expect(tester.getSize(source).width, closeTo(initial, .01));

      // A long jump keeps all three labels and their tap targets fixed.
      await tester.tap(find.byType(Tab).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getSize(source).width, closeTo(initial, .01));
      await _finishTransition(tester);
      expect(tabs.index, EventListTab.user.index);
    });
  }
}
