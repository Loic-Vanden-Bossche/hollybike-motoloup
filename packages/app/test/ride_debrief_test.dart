import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_caller_participation_step_journey.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/details/personal_journey.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user_journey/debrief/ride_debrief.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/user_journey/debrief/turn_profile.dart';
import 'package:hollybike/user_journey/services/user_journey_api.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/user_journey/widgets/user_journey_content.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

class _Events extends Fake implements EventRepository {}

class _Members extends Fake implements EventParticipationRepository {}

class _Download extends Fake implements Downloader {}

class _Profile extends Fake implements ProfileBloc {
  @override
  ProfileState get state => InitialProfileState();
  @override
  Stream<ProfileState> get stream => const Stream.empty();
  @override
  ProfileLoadEvent? get currentProfile => null;
}

final journey = UserJourney.fromJson({
  'id': 42,
  'file': 'trace',
  'name': 'Les balcons du Vercors',
  'total_distance': 82400,
  'total_time': 8990,
  'max_speed': 22.0,
  'avg_speed': 10.1,
  'max_elevation': 1410.0,
  'min_elevation': 305.0,
  'total_elevation_gain': 1580.0,
  'total_elevation_loss': 1120.0,
  'created_at': '2026-06-06T09:00:00Z',
  'event_id': 1,
  'is_better_than': {'max_speed': 100.0, 'max_g_force': 65.0},
});

RideData data(int id, String who, int extra) => {
  'id': id,
  'mine': id == 42,
  'name': who,
  'distance': 82400 + extra * 200,
  'seconds': 8990 + extra,
  'gain': 1580 + extra,
  'summit': 1410,
  'road': {
    'left': 56,
    'right': 54 + extra,
    'hairpins': 8,
    'moving': 6700 + extra,
    'stopped': 2290,
    'pauses': 3,
    'unknown': 0,
    'sectors': [2, 4, 8, 7, 16, 19, 10, 14, 9, 13, 6, 2 + extra],
  },
};

void main() {
  loadVisualFonts();
  testWidgets('La carte du bilan ouvre le trajet personnel de l’étape choisie', (
    tester,
  ) async {
    final initial = EventDetails.empty();
    final details = initial.copyWith(
      event: initial.event.copyWith(id: 1),
      callerParticipation: EventCallerParticipation(
        userId: 7,
        role: EventRole.member,
        joinedDateTime: DateTime(2026, 6, 6),
        journey: null,
        hasRecordedPositions: false,
        stepJourneys: [
          for (final step in [4, 5])
            EventCallerParticipationStepJourney(
              stepId: step,
              hasRecordedPositions: false,
              journey: journey.copyWith(
                id: 40 + step,
                stepName: 'Étape $step',
                file: 'trace-$step',
                totalDistance: step == 4 ? 82400 : null,
              ),
            ),
        ],
      ),
    );
    final router = RootStackRouter.build(
      routes: [
        NamedRouteDef(
          name: 'Debrief',
          path: '/',
          builder: (_, _) => Scaffold(
            body: ListView(
              children: [PersonalJourney(details: details, onPhotos: () {})],
            ),
          ),
        ),
        NamedRouteDef(
          name: UserJourneyMapRoute.name,
          path: '/map',
          builder: (_, data) {
            final args = data.argsAs<UserJourneyMapRouteArgs>();
            return Text(
              '${args.eventId} · ${args.stepId} · ${args.journeyId} · ${args.fileUrl}',
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: HollyTheme.dark, routerConfig: router.config()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mon bilan moto · ≥ 82,4 km'), findsOneWidget);
    expect(find.text('2 trajets synchronisés'), findsOneWidget);
    expect(find.text('Découvertes et badges de cette sortie'), findsOneWidget);
    await tester.tap(find.text('Carte de mon trajet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Étape 5'));
    await tester.pumpAndSettle();
    expect(find.text('1 · 5 · 45 · trace-5'), findsOneWidget);
  });

  test('medians include real zeros, omit missing values and normalize each ride separately', () {
    final rows = [
      RideSummary.read(data(1, 'A', 0)),
      RideSummary.read(data(2, 'B', 1)..['gain'] = 0),
      RideSummary.read(
        data(3, 'C', 3)
          ..['gain'] = null
          ..['distance'] = 0
          ..['road'] = null,
      ),
    ];
    expect(RideMetric.gain.median(rows), (value: 790, count: 2));
    expect(RideMetric.turns.median(rows), (value: 110.5, count: 2));
    expect(
      RideMetric.density.median(rows)!.value,
      closeTo((110 / 8.24 + 111 / 8.26) / 2, .00001),
    );
    expect(RideMetric.hairpins.median(rows.skip(2)), isNull);
    expect(rideTime(12), '12 s');
    expect(rideTime(3660), '1 h 01');
    expect(rideDistance(82400), '82,4 km');
  });

  for (final mode in ['night', 'day', 'large', 'landscape']) {
    testWidgets('recorded ride → inspect turns → group → individual · $mode', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = switch (mode) {
        'large' => const Size(320, 680),
        'landscape' => const Size(740, 320),
        _ => const Size(390, 860),
      };
      addTearDown(t.view.reset);
      final key = GlobalKey();
      final client = DioClient(host: 'https://test.invalid');
      int calls = 0;
      client.dio.interceptors.clear();
      client.addInterceptor(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            calls++;
            expect(request.path, '/user-journeys/42/debrief');
            handler.resolve(
              Response(
                requestOptions: request,
                data: [
                  data(42, 'Anaïs', 0),
                  data(7, 'Camille', 6),
                  data(8, 'Robin', 2),
                  data(9, 'Lou', 1)..['road'] = null,
                  data(10, 'Émilie des montagnes et des grands lacs', 4),
                ],
              ),
            );
          },
        ),
      );
      final repository = UserJourneyRepository(
        userJourneyApi: UserJourneyApi(client: client, downloader: _Download()),
      );
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MultiRepositoryProvider(
            providers: [
              RepositoryProvider.value(value: repository),
              RepositoryProvider<EventRepository>.value(value: _Events()),
              RepositoryProvider<EventParticipationRepository>.value(
                value: _Members(),
              ),
              BlocProvider<ProfileBloc>.value(value: _Profile()),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: mode == 'day' ? HollyTheme.light : HollyTheme.dark,
              builder: (ctx, child) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(
                  textScaler: TextScaler.linear(mode == 'large' ? 1.7 : 1),
                  disableAnimations: mode == 'large',
                ),
                child: child!,
              ),
              home: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (mode == 'day')
                      PersonalJourney(
                        onPhotos: () {},
                        details: EventDetails.empty().copyWith(
                          callerParticipation: EventCallerParticipation(
                            userId: 1,
                            isImagesPublic: false,
                            role: EventRole.member,
                            joinedDateTime: DateTime.utc(2026, 1, 1),
                            journey: journey,
                            hasRecordedPositions: false,
                            stepJourneys: [
                              EventCallerParticipationStepJourney(
                                stepId: 4,
                                journey: journey.copyWith(
                                  id: 41,
                                  stepName: 'Les Écouges',
                                ),
                                hasRecordedPositions: false,
                              ),
                              EventCallerParticipationStepJourney(
                                stepId: 5,
                                journey: journey.copyWith(
                                  stepName: 'Col du Rousset',
                                ),
                                hasRecordedPositions: false,
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      UserJourneyContent(
                        existingJourney: journey,
                        isCurrentEvent: false,
                        showDate: true,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(calls, 0);
      if (mode == 'day') {
        expect(find.text('Mon carnet'), findsOneWidget);
        await capture(t, key, 'bilan-actions');
        await t.tap(find.text('Mon bilan moto · 164,8 km'));
        await t.pumpAndSettle();
        await capture(t, key, 'choisir-etape');
        expect(calls, 0);
        await t.tap(find.text('Col du Rousset'));
      } else {
        await t.tap(find.text('Bilan moto et comparaison'));
      }
      await t.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Votre score de rider'), findsNothing);
      expect(find.text('110 virages'), findsOneWidget);
      if (mode == 'day') {
        expect(find.text('Col du Rousset'), findsOneWidget);
      }
      await capture(t, key, 'bilan-$mode');
      if (mode == 'night') {
        final plot = find
            .descendant(
              of: find.byType(TurnProfile),
              matching: find.byType(CustomPaint),
            )
            .last;
        await t.tapAt(t.getTopLeft(plot) + const Offset(5, 30));
        await t.pumpAndSettle();
        expect(find.text('Portion 1 sur 12'), findsOneWidget);
        await t.drag(plot, const Offset(0, -360));
        await t.pumpAndSettle();
        expect(find.text('En selle'), findsOneWidget);
        await capture(t, key, 'temps');
      }
      await t.tap(find.text('Comparer'));
      await t.pumpAndSettle();
      expect(find.text('Médiane du groupe'), findsOneWidget);
      if (mode != 'landscape') {
        expect(find.text('Virages · 3/4'), findsOneWidget);
      }
      await capture(t, key, 'comparaison-$mode');
      await t.tap(find.text('Médiane du groupe'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Camille'));
      await t.pumpAndSettle();
      await t.tap(find.text('Camille'));
      await t.pumpAndSettle();
      if (mode == 'landscape') {
        await t.drag(find.text('Comparer avec'), const Offset(0, -110));
        await t.pumpAndSettle();
      }
      expect(find.text('116'), findsOneWidget);
      expect(find.text('−6'), findsOneWidget);
      expect(find.text('−0,6'), findsOneWidget);
      expect(find.textContaining('Vitesse'), findsNothing);
      expect(calls, 1);
      expect(t.takeException(), isNull);
      await capture(t, key, 'participant-$mode');
    });
  }

  testWidgets(
    'a participant opens against my ride and can search another rider with missing GPS',
    (t) async {
      final rows = [
        data(6, 'Solène', 2),
        data(42, 'Anaïs', 0),
        for (int i = 1; i <= 8; i++) data(i + 10, 'Pilote $i', i),
        data(20, 'Baptiste', 2)..['road'] = null,
      ].map(RideSummary.read).toList();
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: Scaffold(
            body: RideDebrief(
              journey: journey.copyWith(id: 6),
              rider: 'Solène',
              load: (_) async => rows,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Mes capteurs'), findsNothing);
      await t.tap(find.text('Comparer'));
      await t.pumpAndSettle();
      expect(find.text('Vous'), findsWidgets);
      await t.tap(find.text('Comparer avec'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'BAPT');
      await t.pumpAndSettle();
      await t.tap(find.text('Baptiste'));
      await t.pumpAndSettle();
      expect(find.text('Virages'), findsNothing);
      expect(find.text('Distance'), findsOneWidget);
      expect(find.text('Baptiste'), findsWidgets);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'personal values survive a missing report, retry handles a solo recording',
    (t) async {
      int calls = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: Scaffold(
            body: RideDebrief(
              journey: journey,
              load: (_) async {
                if (++calls == 1) throw StateError('offline');
                return [RideSummary.read(data(42, 'Anaïs', 0))];
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('82,4 km'), findsOneWidget);
      await t.tap(find.text('Comparer'));
      await t.pumpAndSettle();
      expect(find.text('Comparaison indisponible'), findsOneWidget);
      await t.tap(find.text('Actualiser'));
      await t.pumpAndSettle();
      expect(find.text('Pas encore de comparaison'), findsOneWidget);
      await t.tap(find.text('Bilan moto'));
      await t.pumpAndSettle();
      expect(find.text('110 virages'), findsOneWidget);
    },
  );
}
