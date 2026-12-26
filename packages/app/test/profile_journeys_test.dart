import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_bloc.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/profile/widgets/profile_journeys.dart';
import 'package:hollybike/search/widgets/gpx_export.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:hollybike/ui/widgets/slivers/pinned_tab_header.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/services/user_journey_api.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/widgets/journey_history_card.dart';
import 'package:hollybike/user_journey/widgets/user_journey_list_modal.dart';
import 'package:hollybike/user_journey/widgets/user_journey_modal.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'preview_test_store.dart';

final _session = AuthSession(
  deviceId: 'demo',
  host: 'https://test.invalid',
  email: 'demo@test.invalid',
  token: '',
  refreshToken: '',
);

class _Auth extends Fake implements AuthBloc {
  final changes = StreamController<AuthState>.broadcast();
  @override
  Stream<AuthState> get stream => changes.stream;
  @override
  AuthState state = AuthConnected(authSession: _session);
}

class _Persistence extends Fake implements AuthPersistence {
  @override
  Future<AuthSession?> get currentSession async => _session;
}

class _Router extends Fake implements StackRouter {
  PageRouteInfo? last;
  @override
  Future<T?> push<T extends Object?>(
    PageRouteInfo route, {
    OnNavigationFailure? onFailure,
  }) async {
    last = route;
    return null;
  }
}

class _Profile extends Fake implements ProfileBloc {
  @override
  ProfileState get state => InitialProfileState();
  @override
  Stream<ProfileState> get stream => const Stream.empty();
  @override
  ProfileLoadEvent? get currentProfile => null;
}

class _Download extends Fake implements Downloader {
  final requests = <(String, String, bool, String?)>[];
  @override
  Future<void> downloadFile(
    String route,
    String fileName, {
    bool authenticate = false,
    Map<String, String> extraHeaders = const {},
  }) async {
    requests.add((route, fileName, authenticate, extraHeaders['Accept']));
  }
}

class _Events extends Fake implements EventRepository {}

class _Members extends Fake implements EventParticipationRepository {}

const _sample = [
  [
    [6.0, 45.1],
    [6.02, 45.04],
    [6.06, 45.08],
    [6.09, 45.03],
    [6.13, 45.05],
    [6.15, 45.02],
    [6.17, 45.07],
    [6.12, 45.12],
    [6.09, 45.125],
    [6.11, 45.15],
    [6.16, 45.16],
  ],
  [
    [6.05, 45.03],
    [6.0, 45.05],
    [6.03, 45.09],
    [6.07, 45.10],
    [6.08, 45.15],
    [6.14, 45.15],
    [6.16, 45.1],
    [6.13, 45.06],
    [6.10, 45.04],
    [6.06, 45.05],
    [6.09, 45.08],
  ],
  [
    [6.17, 45.08],
    [6.1, 45.06],
    [6.12, 45.09],
    [6.06, 45.07],
    [6.0, 45.105],
    [6.06, 45.14],
    [6.15, 45.12],
    [6.13, 45.145],
    [6.21, 45.16],
    [6.23, 45.11],
  ],
];

typedef _Json = Map<String, dynamic>;

class _History {
  final key = GlobalKey();
  final router = _Router();
  final download = _Download();
  final auth = _Auth();
  final queries = <_Json>[];
  final outlines = <String>[];
  final client = DioClient(authPersistence: _Persistence());
  final rider = MinimalUser.empty().copyWith(id: 5, username: 'Charlie');
  bool offline = false;
  int debriefs = 0;
  String? selected;
  final _items = <_Json>[
    for (final (i, title) in [
      'Lumières de Chambéry',
      'Les quais au crépuscule',
      'Col du Granier',
      'La boucle des Bauges',
    ].indexed)
      {
        'id': i + 1,
        'created_at': [
          '2026-12-18T18:39:00',
          '2026-12-18T17:28:00',
          '2026-12-17T19:35:00',
          '2026-11-25T10:39:00',
        ][i],
        'file': 'trace-${i + 1}',
        if (i < 2) 'event_name': 'Les quais en habits de fête · Démo',
        if (i < 2) 'step_name': title,
        if (i < 2) 'event_id': 12,
        if (i < 2) 'step_id': 13 + i,
        'name': title,
        if (i != 3) ...{
          'total_distance': [11000, 14500, 84200][i],
          'total_time': [1740, 1440, 8450][i],
          'total_elevation_gain': [85, 144, 1220][i],
          'max_elevation': [298, 317, 1686][i],
        },
      },
  ];

  _History({bool paged = false}) {
    client.dio.interceptors.clear();
    client.addInterceptor(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          void send(Object data) =>
              handler.resolve(Response(requestOptions: request, data: data));
          if (request.path == '/rider/outlines') {
            final ids = request.queryParameters['ids'] as String;
            outlines.add(ids);
            send([
              for (final id in ids.split(',').map(int.parse))
                if (id < 4)
                  {
                    'id': id,
                    'lines': [_sample[id - 1]],
                  },
            ]);
            return;
          }
          if (request.path.endsWith('/debrief')) {
            debriefs++;
            send([
              {
                'id': 1,
                'name': 'Charlie',
                'mine': false,
                'distance': 11000,
                'seconds': 1740,
                'gain': 85,
                'summit': 298,
              },
            ]);
            return;
          }
          expect(request.path, '/user-journeys/user/5');
          final args = request.queryParameters;
          queries.add(args);
          if (offline) {
            handler.reject(DioException(requestOptions: request));
            return;
          }
          final i = args['page'] as int;
          final results = _items
              .where((j) => j['name'].toString().contains(args['query'] ?? ''))
              .toList();
          if (args['sort'] == 'total_distance.desc') {
            results.sort(
              (a, b) => ((b['total_distance'] ?? 0) as int).compareTo(
                a['total_distance'] ?? 0,
              ),
            );
          }
          final size = paged ? 2 : 10;
          send(<String, dynamic>{
            'page': i,
            'per_page': size,
            'total_page': (results.length / size).ceil(),
            'total_data': results.length,
            'data': results.skip(i * size).take(size).toList(),
          });
        },
      ),
    );
  }

  Future<void> render(
    WidgetTester t, {
    double width = 390,
    double height = 852,
    double scale = 1,
    bool dark = false,
    bool picker = false,
    bool export = false,
    bool header = false,
    bool mine = true,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, height);
    addTearDown(t.view.reset);
    addTearDown(auth.changes.close);
    final repo = UserJourneyRepository(
      userJourneyApi: UserJourneyApi(client: client, downloader: download),
    );
    final list = ProfileJourneys(user: rider, isMe: mine);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(value: client),
            RepositoryProvider.value(value: repo),
            RepositoryProvider<AuthBloc>.value(value: auth),
            RepositoryProvider<EventRepository>.value(value: _Events()),
            RepositoryProvider<EventParticipationRepository>.value(
              value: _Members(),
            ),
            BlocProvider<ProfileBloc>.value(value: _Profile()),
            BlocProvider(
              create: (_) => ProfileJourneysBloc(
                userJourneyRepository: repo,
                userId: rider.id,
              ),
            ),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? HollyTheme.dark : HollyTheme.light,
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(ctx)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: StackRouterScope(
                controller: router,
                stateHash: 0,
                child: child!,
              ),
            ),
            home: Scaffold(
              body: export
                  ? Builder(
                      builder: (context) => TextButton(
                        onPressed: () =>
                            showGpxExport(context, rider, _session.key),
                        child: const Text('Exporter'),
                      ),
                    )
                  : picker
                  ? Builder(
                      builder: (context) => TextButton(
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => UserJourneyListModal(
                            session: _session.key,
                            user: rider,
                            fileSelected: (s) => selected = s,
                          ),
                        ),
                        child: const Text('Importer'),
                      ),
                    )
                  : DefaultTabController(
                      length: 3,
                      initialIndex: 2,
                      child: Stack(
                        children: [
                          const Positioned.fill(child: RideBackdrop()),
                          NestedScrollView(
                            headerSliverBuilder: (_, _) => [
                              if (header)
                                SliverToBoxAdapter(
                                  child: RiderEntry(owner: rider.id),
                                ),
                              const PinnedTabHeader(
                                topInset: 0,
                                child: GlassTabBar(
                                  blur: false,
                                  margin: EdgeInsets.zero,
                                  compactIndex: 2,
                                  showCompactLabels: true,
                                  keepLabelsVisible: true,
                                  items: [
                                    GlassTabItem(
                                      icon: Icons.event_rounded,
                                      label: 'Sorties',
                                    ),
                                    GlassTabItem(
                                      icon: Icons.image_rounded,
                                      label: 'Photos',
                                    ),
                                    GlassTabItem(
                                      icon: Icons.route_rounded,
                                      label: 'Trajets',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            body: TabBarView(
                              children: [
                                const SizedBox(),
                                const SizedBox(),
                                list,
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }
}

void main() {
  loadVisualFonts();
  late TestPreviewStore store;
  setUp(() {
    store = TestPreviewStore()..install();
  });
  for (final (mode, width, scale) in [
    ('jour', 390.0, 1.0),
    ('nuit', 360.0, 1.0),
    ('compact', 320.0, 1.8),
  ]) {
    testWidgets('Trajets du profil · $mode', (t) async {
      final demo = _History();
      await demo.render(t, width: width, scale: scale, dark: mode == 'nuit');
      expect(
        find.descendant(
          of: find.byType(GlassTabBar),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(find.text('Lumières de Chambéry'), findsOneWidget);
      expect(find.text('Décembre 2026'), findsOneWidget);
      expect(find.text('11 km'), findsOneWidget);
      expect(find.text('29 min'), findsOneWidget);
      expect(demo.outlines, ['1,2,3,4']);
      expect(demo.debriefs, 0);
      await capture(t, demo.key, 'trajets-$mode');
      if (mode == 'jour') {
        await t.tap(find.text('Bilan').first);
        await t.pumpAndSettle();
        expect(find.byType(UserJourneyModal), findsOneWidget);
        expect(demo.debriefs, 1);
      }
    });
  }
  testWidgets(
    'La sélection récupère la miniature du profil sans appeler les tracés',
    (t) async {
      final profile = _History().._items.removeRange(1, 4);
      await profile.render(t);
      expect(profile.outlines, ['1']);
      store.seed(store.reads.single);
      await t.pumpWidget(const SizedBox.shrink());
      t.binding.handleMemoryPressure();

      final picker = _History().._items.removeRange(1, 4);
      picker._items.first['file'] = 'trace-1?signature=renewed';
      await picker.render(t, picker: true, width: 320);
      await t.tap(find.text('Importer'));
      await t.pumpAndSettle();
      expect(picker.outlines, isEmpty);
      expect(store.reads, hasLength(2));
      expect(store.reads.last, store.reads.first);
      expect(
        find.descendant(
          of: find.byType(JourneyHistoryCard),
          matching: find.byType(RawImage),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('Recherche différée, tri sur le serveur et retour aux trajets', (
    t,
  ) async {
    final demo = _History();
    await demo.render(t, mine: false);
    expect(demo.outlines, isEmpty);
    await t.tap(find.byTooltip('Rechercher un trajet'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'rien');
    await t.pump(const Duration(milliseconds: 200));
    expect(demo.queries, hasLength(1));
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpAndSettle();
    expect(find.text('Aucun trajet trouvé'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Col');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(find.text('Col du Granier'), findsOneWidget);
    await t.tap(find.byIcon(Icons.swap_vert_rounded));
    await t.pumpAndSettle();
    await capture(t, demo.key, 'tri');
    await t.tap(find.text('Distance décroissante'));
    await t.pumpAndSettle();
    expect(demo.queries.last['query'], 'Col');
    expect(demo.queries.last['sort'], 'total_distance.desc');
    await t.tap(find.byTooltip('Fermer la recherche'));
    await t.pumpAndSettle();
    expect(demo.queries.last.containsKey('query'), isFalse);
    expect(find.text('4 trajets'), findsOneWidget);
    expect(find.text('Décembre 2026'), findsNothing);
    expect(
      t
          .widget<JourneyHistoryCard>(find.byType(JourneyHistoryCard).first)
          .journey
          .id,
      3,
    );
    expect(demo.outlines, isEmpty);
    await capture(t, demo.key, 'tri-distance');
  });
  testWidgets('La vignette ouvre directement la carte de la bonne étape', (
    t,
  ) async {
    final demo = _History();
    await demo.render(t);
    await t.tap(find.byTooltip('Voir sur la carte · Les quais au crépuscule'));
    await t.pumpAndSettle();
    final args = (demo.router.last as UserJourneyMapRoute).args!;
    expect((args.journeyId, args.eventId, args.stepId), (2, 12, 14));
    expect(args.fileUrl, 'trace-2');
    expect(demo.debriefs, 0);
  });

  testWidgets('Exporter lance le GPX uniquement après le choix du trajet', (
    t,
  ) async {
    final demo = _History();
    await demo.render(t, export: true, width: 320);
    await t.tap(find.text('Exporter'));
    await t.pumpAndSettle();
    expect(find.text('Exporter un GPX'), findsOneWidget);
    expect(demo.download.requests, isEmpty);
    await capture(t, demo.key, 'explorer-gpx');
    await t.tap(find.text('Choisir').first);
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 3));
    expect(demo.download.requests, [
      ('/user-journeys/1/file', 'HollyBike-2026-12-18-1.gpx', true, 'gpx'),
    ]);
    expect(find.text('Exporter un GPX'), findsNothing);
  });

  testWidgets('Un changement de compte bloque l’export GPX ouvert', (t) async {
    final demo = _History();
    await demo.render(t, export: true);
    await t.tap(find.text('Exporter'));
    await t.pumpAndSettle();
    expect(find.byType(JourneyHistoryCard), findsWidgets);
    demo.auth.changes.add(demo.auth.state = const AuthDisconnected());
    await t.pumpAndSettle();
    expect(find.byType(JourneyHistoryCard), findsNothing);
    expect(find.text('Le compte a changé. Rouvrez l’export.'), findsOneWidget);
    expect(demo.download.requests, isEmpty);
  });

  testWidgets('Recherche en import sur un petit écran avec le clavier', (
    t,
  ) async {
    final demo = _History();
    await demo.render(t, picker: true, width: 320, height: 620);
    await t.tap(find.text('Importer'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Rechercher un trajet'));
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    await t.enterText(find.byType(TextField), 'Col');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(find.text('Col du Granier'), findsOneWidget);
    expect(t.getBottomLeft(find.byType(TextField)).dy, lessThan(300));
    expect(demo.selected, isNull);
  });

  testWidgets('Le profil conserve ses accès au carnet, même sans trajet', (
    t,
  ) async {
    final demo = _History();
    await demo.render(t, header: true);
    expect(find.text('Mon espace moto'), findsOneWidget);
    await capture(t, demo.key, 'profil');
    demo._items.clear();
    await t.drag(find.byType(JourneyHistoryCard).first, const Offset(0, 390));
    await t.pumpAndSettle();
    expect(find.text('Ouvrir mon carnet'), findsOneWidget);
    expect(find.text('Aucun trajet de club enregistré'), findsOneWidget);
  });

  testWidgets('Reprise après erreur et pagination dans le profil', (t) async {
    final demo = _History(paged: true)..offline = true;
    await demo.render(t, height: 480);
    expect(find.text('Trajets indisponibles'), findsOneWidget);
    demo.offline = false;
    await t.tap(find.text('Réessayer'));
    await t.pumpAndSettle();
    expect(demo.queries.map((q) => q['page']), [0, 0]);
    await t.drag(find.byType(JourneyHistoryCard).first, const Offset(0, -180));
    await t.pumpAndSettle();
    expect(demo.queries.map((q) => q['page']), [0, 0, 1]);
    expect(demo.outlines, ['1,2', '3,4']);
    expect(find.text('Col du Granier'), findsOneWidget);
  });

  testWidgets('Un changement de tri réutilise les tracés déjà chargés', (
    t,
  ) async {
    final demo = _History();
    await demo.render(t, width: 320, scale: 1.8);
    await t.tap(find.byIcon(Icons.swap_vert_rounded));
    await t.pumpAndSettle();
    await t.tap(find.text('Distance décroissante'));
    await t.pumpAndSettle();
    expect(demo.outlines, ['1,2,3,4']);
    expect(find.text('Distance décroissante'), findsOneWidget);
    expect(find.text('Col du Granier'), findsOneWidget);
  });

  testWidgets('La déconnexion retire les trajets de la sélection en cours', (
    t,
  ) async {
    final demo = _History();
    await demo.render(t, picker: true);
    await t.tap(find.text('Importer'));
    await t.pumpAndSettle();
    expect(find.text('Choisir'), findsWidgets);
    demo.auth.state = const AuthDisconnected();
    demo.auth.changes.add(demo.auth.state);
    await t.pumpAndSettle();
    expect(find.byType(JourneyHistoryCard), findsNothing);
    expect(find.text('Choisir'), findsNothing);
    expect(demo.selected, isNull);
  });

  testWidgets('Sélection, détails et suite dans la feuille d’import', (
    t,
  ) async {
    final demo = _History(paged: true);
    await demo.render(t, picker: true, width: 320);
    await t.tap(find.text('Importer'));
    await t.pumpAndSettle();
    final picker = find.byType(UserJourneyListModal);
    expect(picker, findsOneWidget);
    for (final filter in [BackdropFilter, ImageFiltered]) {
      expect(
        find.descendant(of: picker, matching: find.byType(filter)),
        findsNothing,
      );
    }
    await capture(t, demo.key, 'import');
    await t.drag(find.byType(JourneyHistoryCard).first, const Offset(0, -242));
    await t.pumpAndSettle();
    expect(demo.queries.map((q) => q['page']), [0, 1]);
    expect(demo.outlines, ['1,2', '3,4']);
    expect(demo.selected, isNull);
    await t.ensureVisible(find.text('Choisir').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Choisir').last);
    await t.pumpAndSettle();
    expect(demo.selected, 'trace-4');
  });
}
