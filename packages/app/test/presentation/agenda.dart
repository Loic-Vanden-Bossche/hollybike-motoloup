import 'package:auto_route/auto_route.dart';

import 'dart:io';
import 'dart:convert';

import 'package:hollybike/profile/screens/profile_screen.dart';
import 'package:hollybike/event/widgets/journey/journey_import_review.dart';
import 'package:hollybike/journey/utils/journey_import_trace.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';

import '../../tool/studio/pass.dart';

import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/screens/events_screen.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/notification/bloc/notification_bloc.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/search/bloc/search_bloc.dart';
import 'package:hollybike/search/bloc/search_event.dart';
import 'package:hollybike/search/screens/search_screen.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test/event/poll_fixture.dart';
import '../../test/event/visual_helpers.dart';
import '../../tool/studio/fixtures.dart';
import '../../tool/presentation/capture.dart';
import '../../tool/presentation/media.dart' show cacheCampaign;

class _Auth extends ReadOnly implements AuthBloc {
  @override
  final state = AuthConnected(authSession: account);
  @override
  Stream<AuthState> get stream => const Stream.empty();
}

class _Profile extends ReadOnly implements ProfileBloc {
  @override
  UserLoadSuccessEvent getUserById(int id) => UserLoadSuccessEvent(
    observerSession: account,
    id: id,
    user: _Profiles().members.firstWhere((u) => u.id == id),
  );
  @override
  final ProfileLoadSuccessEvent currentProfile = ProfileLoadSuccessEvent(
    session: account,
    profile: Profile.fromJson({
      'id': 12,
      'email': account.email,
      'username': 'Camille',
      'scope': 'User',
      'status': 'Enabled',
      'last_login': '2026-09-10T12:00:00Z',
      'association': {'id': 1, 'name': 'HollyBike', 'status': 'Enabled'},
    }),
  );
  @override
  ProfileState get state => ProfileState(
    profilesLoad: [currentProfile],
    usersLoad: const [],
    currentSession: account,
  );
  @override
  Stream<ProfileState> get stream => const Stream.empty();
}

class _Position extends ReadOnly implements MyPositionBloc {
  @override
  final state = const MyPositionState();
  @override
  Stream<MyPositionState> get stream => const Stream.empty();
}

class _Inbox extends ReadOnly implements NotificationBloc {
  @override
  final state = NotificationInitial();
  @override
  Stream<NotificationState> get stream => const Stream.empty();
}

class _Profiles extends ReadOnly implements ProfileRepository {
  final members = [
    for (final (i, name) in [
      'Léa Martin',
      'Léandre Roy',
      'Camille Roche',
    ].indexed)
      MinimalUser.empty().copyWith(
        username: name,
        id: 10 + i,
        profilePicture: 'https://demo.invalid/portrait/$i.jpg',
      ),
  ];
  @override
  Future<PaginatedList<MinimalUser>> searchProfiles(
    int? page,
    int size,
    String query,
  ) async {
    final results = members
        .where((u) => u.username.toLowerCase().contains(query.toLowerCase()))
        .toList();
    return PaginatedList(
      page: page ?? 0,
      perPage: size,
      totalPages: 1,
      totalItems: results.length,
      items: results,
    );
  }
}

class _Club extends Club {
  _Club(super.now) {
    for (var i = 0; i < events.length; i++) {
      final d = DateUtils.dateOnly(now)
          .add(Duration(days: 2 + i * 7, hours: 9, minutes: 30));
      events[i] = events[i].copyWith(
        startDate: d,
        endDate: d.add(const Duration(hours: 7)),
        status: EventStatusState.scheduled,
      );
    }
  }
  late final past = [
    for (final (i, n) in [
      'Les balcons du Vercors',
      'Le col du Télégraphe',
      'La route de la Romanche',
    ].indexed)
      events[i].copyWith(
        id: 10 + i,
        name: n,
        status: EventStatusState.finished,
        image: 'https://demo.invalid/archive/$i.jpg',
        startDate: DateUtils.dateOnly(now)
            .subtract(Duration(days: 4 + i * 12, hours: 15)),
        endDate: DateUtils.dateOnly(now)
            .subtract(Duration(days: 4 + i * 12, hours: 8)),
      ),
  ];
  @override
  Future<PaginatedList<MinimalEvent>> getEvents(
    String? requestType,
    int page,
    int eventsPerPage, {
    int? userId,
    int? sectionId,
    String? query,
  }) async {
    final rows = switch (requestType) {
      'archived' => past,
      'future' => events,
      'participating' => events.take(2).toList(),
      _ =>
        [...events, ...past]
            .where(
              (e) => e.name.toLowerCase().contains(query?.toLowerCase() ?? ''),
            )
            .toList(),
    };
    return PaginatedList(
      page: page,
      perPage: eventsPerPage,
      totalPages: 1,
      totalItems: rows.length,
      items: rows,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  testWidgets('Agenda et recherche', (t) => openAgenda(t));
}

Future<void> openAgenda(WidgetTester t, {bool afterLogin = false}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.reset);
  final club = _Club(DateTime.now());
  final raw = File('tool/studio/data/galibier.json').readAsStringSync();
  final gallery = Pass(raw);
  final profiles = _Profiles();
  final polls = PollClub();
  for (var i = 0; i < 3; i++) {
    await cacheCampaign(
      t,
      club.events[i].imageProvider,
      'photos/covers/${["galibier", "grave", "alpages"][i]}.jpg',
    );
    await cacheCampaign(
      t,
      club.past[i].imageProvider,
      'photos/covers/${["vercors", "sommet", "trip"][i]}.jpg',
    );
    for (final width in [48, 80]) {
      final network = NetworkImage(profiles.members[i].profilePicture!);
      final resize = ResizeImage(network, width: width);
      await cacheCampaign(t, resize, 'photos/portraits/${[2, 3, 1][i]}.jpg');
    }
  }
  final client = DioClient(authPersistence: PollAccount()..user = account);
  client.dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (request, handler) async {
        final data = switch (request.path) {
          '/ride-polls' => await polls.load(),
          '/ride-polls/11' => polls.payload,
          _ => {'unread': 3, 'items': []},
        };
        handler.resolve(
          Response(requestOptions: request, statusCode: 200, data: data),
        );
      },
    ),
  );
  final router = RootStackRouter.build(
    routes: [
      NamedRouteDef(
        name: 'EventsRoute',
        path: '/',
        builder: (ctx, _) => const EventsScreen().wrappedRoute(ctx),
      ),
      NamedRouteDef(
        name: 'ProfileRoute',
        path: '/profile/:id',
        builder: (ctx, data) =>
            ProfileScreen(urlId: data.params.getString('id')),
      ),
      NamedRouteDef(
        name: 'SearchRoute',
        path: '/search',
        builder: (ctx, _) => const SearchScreen(),
      ),
    ],
  );
  final library = OfflineLibrary(
    api: (_, [payload]) => throw UnsupportedError('offline'),
    directory: () => throw UnsupportedError('local'),
    live: () async => false,
    session: account.key,
  );
  final repository = EventRepository(eventApi: club);
  final key = GlobalKey();
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MultiProvider(
        providers: [
          RepositoryProvider<ImageRepository>.value(
            value: ImageRepository(imageApi: gallery),
          ),
          RepositoryProvider<UserJourneyRepository>.value(value: gallery),
          RepositoryProvider<DioClient>.value(value: client),
          RepositoryProvider<EventRepository>.value(value: repository),
          ListenableProvider<OfflineLibrary?>.value(value: library),
          BlocProvider<AuthBloc>.value(value: _Auth()),
          BlocProvider<ProfileBloc>.value(value: _Profile()),
          BlocProvider<MyPositionBloc>.value(value: _Position()),
          BlocProvider<NotificationBloc>.value(value: _Inbox()),
          BlocProvider<SearchBloc>(
            create: (_) => SearchBloc(
              eventRepository: repository,
              profileRepository: profiles,
            )..add(SubscribeToEventsSearch()),
          ),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('fr', 'FR')],
          locale: const Locale('fr', 'FR'),
          theme: HollyTheme.dark,
          routerConfig: router.config(),
        ),
      ),
    ),
  );
  Future<void> wait() async {
    for (var i = 0; i < 16; ++i) {
      await t.pump(const Duration(milliseconds: 90));
    }
  }

  Future<void> tap(String label) async {
    await t.tap(find.text(label).hitTestable().first);
    await wait();
  }

  Future<void> search(String q) async {
    await t.enterText(find.byType(TextField).first, q);
    await wait();
  }

  await wait();
  if (afterLogin) {
    await snap(
      t,
      key,
      '10-connexion',
      'login',
      'Bienvenue dans le club',
      'Une fois connectée, Camille retrouve son agenda personnel.',
    );
    await t.pumpWidget(const SizedBox.shrink());
    client.dio.close();
    library.dispose();
    router.dispose();
    return;
  }
  await snap(
    t,
    key,
    'a01',
    'agenda departure',
    'Votre prochain départ',
    'Camille retrouve la sortie qui arrive et les préparatifs du jour.',
  );
  await tap('Club');
  await snap(
    t,
    key,
    'a02',
    'club',
    'Les propositions du club',
    'Le calendrier rassemble les prochaines sorties et les votes ouverts.',
  );
  await tap('Archives');
  await snap(
    t,
    key,
    'a03',
    'archives',
    'Les sorties passées',
    'Les archives permettent de retrouver les étapes, les photos et le bilan.',
  );
  router.pushPath('/search');
  await wait();
  await snap(
    t,
    key,
    'b01',
    'tools',
    'Explorer HollyBike',
    'Les outils de la route et de la vie du club sont réunis ici.',
  );
  await search('Galibier');
  await snap(
    t,
    key,
    'b02',
    'search',
    'Retrouver une sortie',
    'Une partie du nom suffit pour revoir la route du Galibier.',
  );
  await search('Léa');
  await snap(
    t,
    key,
    'b03',
    'search',
    'Retrouver une personne',
    'La même recherche permet de retrouver les membres de l’association.',
  );
  await tap('Léa Martin');
  expect(find.byType(ProfileScreen), findsOneWidget);
  await snap(
    t,
    key,
    'a01',
    'member',
    'Une compagne de route',
    'Le profil de Léa rassemble les sorties, les photos et les trajets qu’elle partage.',
  );
  await t.binding.handlePopRoute();
  await wait();
  await search('sondage');
  await snap(
    t,
    key,
    'b04',
    'shortcut',
    'Un raccourci direct',
    'La recherche retrouve aussi les outils du club.',
  );
  await tap('Sondages du club');
  await snap(
    t,
    key,
    'b05',
    'shortcut',
    'Du bon côté du vote',
    'Un geste suffit pour ouvrir la consultation en cours.',
  );
  await t.binding.handlePopRoute();
  await wait();
  await search('');
  await snap(
    t,
    key,
    'b06',
    'recent',
    'Les outils récents',
    'Le dernier outil ouvert reste disponible en tête de liste.',
  );
  await t.binding.handlePopRoute();
  await wait();
  await tap('Club');
  final List points = jsonDecode(raw);
  final document =
      '<gpx><trk><trkseg>${points.map((c) => '<trkpt lat="${c[1]}" lon="${c[0]}"/>').join()}</trkseg></trk></gpx>';
  final geo = jsonEncode({
    'type': 'LineString',
    'coordinates': points.take(points.length * 2 ~/ 3).toList(),
  });
  final review = showRideSheet<File>(
    context: t.element(find.byType(EventsScreen)),
    builder: (_) => JourneyImportReview(
      eventName: 'Le Galibier',
      initial: File('galibier.gpx'),
      pick: () async => File('variante.geojson'),
      load: (f) async => f.path.endsWith('.gpx')
          ? JourneyImportTrace.parse(document, gpx: true)
          : JourneyImportTrace.parse(geo, gpx: false),
    ),
  );
  await wait();
  await snap(
    t,
    key,
    'b01',
    'review',
    'Vérifier le fichier GPX',
    'Avant tout envoi, le pilote peut contrôler le tracé et les coordonnées des extrémités.',
  );
  await tap('Changer de fichier');
  await snap(
    t,
    key,
    'b02',
    'review',
    'Essayer un autre tracé',
    'Le nouvel aperçu remplace le précédent avant validation.',
  );
  await tap('Ajouter à la sortie');
  expect((await review)?.path, 'variante.geojson');
  await tap('Créer');
  await snap(
    t,
    key,
    'a01',
    'new',
    'Préparer une sortie',
    'Un titre et un point de rendez-vous donnent forme à la prochaine balade.',
  );
  await t.enterText(find.byType(TextFormField).first, 'Col du Chat');
  await t.enterText(find.byType(TextFormField).last, 'Parking de la mairie');
  await wait();
  await snap(
    t,
    key,
    'a02',
    'form',
    'Le col du Chat',
    'Camille indique où se retrouver avant d’enregistrer son brouillon.',
  );
  await tap('Définir une durée');
  await snap(
    t,
    key,
    'a025',
    'dates',
    'Préciser la durée',
    'L’organisateur peut aussi définir l’heure de fin de la balade.',
  );
  await tap('Sonder le club');
  await snap(
    t,
    key,
    'a00',
    'poll-create',
    'Et si la date restait ouverte ?',
    'Le formulaire transmet les informations déjà saisies au sondage.',
  );
  await t.pumpWidget(const SizedBox.shrink());
  client.dio.close();
  library.dispose();
  router.dispose();
}
