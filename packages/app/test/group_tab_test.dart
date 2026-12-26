import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/fragments/details/event_group_tab.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/participation/event_caller_participation_step_journey.dart';
import 'package:hollybike/event/types/participation/event_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/details/event_summary_card.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:material_ui/material_ui.dart';

import 'event/poll_fixture.dart';
import 'event/visual_helpers.dart';
import 'waitlist_test.dart' show fixture, ticket;

class _Account extends Fake implements AuthBloc {
  _Account(PollAccount account)
    : state = AuthConnected(authSession: account.user!);
  @override
  final AuthState state;
  @override
  Stream<AuthState> get stream => const Stream.empty();
}

class _Event extends Fake implements EventDetailsBloc {
  _Event(EventDetails details)
    : state = EventDetailsState(eventDetails: details);
  @override
  final EventDetailsState state;
  @override
  Stream<EventDetailsState> get stream => const Stream.empty();
}

class _Recording extends Fake implements MyPositionBloc {
  @override
  MyPositionState get state => const MyPositionState();
  @override
  Stream<MyPositionState> get stream => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  final host = EventParticipation(
    user: MinimalUser.empty().copyWith(id: 1, username: 'Camille'),
    isImagesPublic: false,
    role: EventRole.organizer,
    joinedDateTime: DateTime(2026, 12, 12),
    journey: null,
  );
  final empty = EventDetails.empty();
  final sample = empty.copyWith(
    event: empty.event.copyWith(id: 27, owner: host.user),
    previewParticipants: [host],
    previewParticipantsCount: 1,
    currentStepId: 7,
    journeySteps: [
      for (final id in [5, 7])
        EventJourneyStep(
          name: null,
          id: id,
          journeyId: id,
          position: id,
          isCurrent: false,
          journey: MinimalJourney(
            id: id,
            file: 'parcours',
            start: null,
            end: null,
            destination: null,
            totalDistance: 50000,
            minElevation: null,
            maxElevation: null,
            totalElevationGain: null,
            totalElevationLoss: null,
          ),
        ),
    ],
  );
  late DioClient client;
  late AuthBloc auth;
  final requests = <RequestOptions>[];
  int? selected;
  int visits = 0, refreshes = 0;

  setUp(() {
    selected = null;
    visits = refreshes = 0;
    requests.clear();
    final account = PollAccount();
    auth = _Account(account);
    client = DioClient(authPersistence: account);
    addTearDown(client.dio.close);
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) {
          requests.add(r);
          handler.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: {...fixture(), 'mine': ticket()},
            ),
          );
        },
      ),
    );
  });

  // No position bloc is supplied. The public and historical branches must
  // work independently of the live GPS socket.
  Future<void> open(
    WidgetTester t,
    EventDetails details, {
    EventSummaryRequest? summary,
    bool active = true,
  }) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(370, 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MultiBlocProvider(
        providers: [
          RepositoryProvider.value(value: client),
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<EventDetailsBloc>.value(value: _Event(details)),
          BlocProvider<MyPositionBloc>.value(value: _Recording()),
        ],
        child: MaterialApp(
          theme: HollyTheme.light,
          home: Scaffold(
            body: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverOverlapAbsorber(
                  handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                    context,
                  ),
                  sliver: const SliverToBoxAdapter(child: SizedBox()),
                ),
              ],
              body: EventGroupTab(
                details: details,
                active: active,
                summary: summary,
                onMap: (step) => selected = step,
                onRefreshEvent: () async {
                  refreshes++;
                },
                onPhotos: () => visits++,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final phase in [EventStatusState.scheduled, EventStatusState.now]) {
    testWidgets(
      'a visitor opens the current stage and checks the waitlist in ${phase.name}',
      (t) async {
        await open(
          t,
          sample.copyWith(event: sample.event.copyWith(status: phase)),
        );
        expect(requests, isEmpty);
        expect(find.text('Inscrits'), findsNothing);
        expect(find.text('Mode Ride'), findsNothing);
        await t.tap(find.text('Carte'));
        expect(selected, 7);
        await t.tap(find.text('Participer à la sortie'));
        await t.pumpAndSettle();
        expect(requests.single.method, 'GET');
        expect(requests.single.uri.path, endsWith('/events/27/waitlist'));
        expect(find.text('Liste d’attente · rang 2'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'closed groups keep their directory and restrict republication to the organiser',
    (t) async {
      for (final phase in [
        EventStatusState.canceled,
        EventStatusState.pending,
      ]) {
        final details = sample.copyWith(
          event: sample.event.copyWith(status: phase),
        );
        await open(t, details);
        expect(find.text('Participer à la sortie'), findsNothing);
        expect(find.text('Organisateur de la sortie'), findsOneWidget);
        expect(find.text('Republier la sortie'), findsNothing);
        expect(find.text('Film souvenir'), findsNothing);
        if (phase == EventStatusState.canceled) {
          expect(find.text('Carte'), findsNothing);
          await open(
            t,
            details.copyWith(
              callerParticipation: host.toEventCallerParticipation(),
            ),
          );
          expect(find.text('Republier la sortie'), findsOneWidget);
          expect(find.text('Mes remboursements'), findsOneWidget);
        }
      }
      expect(requests, isEmpty);
    },
  );

  final finished = sample.copyWith(
    event: sample.event.copyWith(status: EventStatusState.finished),
  );

  testWidgets(
    'a failed summary keeps contacts, route and memories usable and offers retry',
    (t) async {
      int reads = 0;
      final request = EventSummaryRequest(() async {
        reads++;
        throw StateError('offline');
      });
      await open(t, finished, summary: request, active: false);
      expect(reads, 0);
      await open(t, finished, summary: request);
      expect(reads, 1);
      expect(find.text('1 participant'), findsOneWidget);
      expect(find.text('Bilan indisponible'), findsOneWidget);
      expect(find.text('Mon bilan moto'), findsNothing);
      expect(find.text('Mes remboursements'), findsNothing);
      expect(find.text('Organisateur de la sortie'), findsOneWidget);
      await t.tap(find.text('Souvenirs'));
      expect(visits, 1);
      await t.tap(find.text('Carte'));
      expect(selected, 7);
      await t.tap(find.byTooltip('Actualiser la sortie'));
      expect(refreshes, 1);
    },
  );

  testWidgets(
    'a participant can close an unfinished recording or compare an individual stage',
    (t) async {
      final member = host.toEventCallerParticipation();
      await open(
        t,
        finished.copyWith(
          callerParticipation: member.copyWith(hasRecordedPositions: true),
        ),
      );
      expect(find.text('Terminer mon trajet'), findsOneWidget);
      expect(find.text('Mon bilan moto'), findsNothing);
      final steps = [
        for (final id in [5, 7])
          EventCallerParticipationStepJourney(
            stepId: id,
            hasRecordedPositions: false,
            journey: UserJourney.fromJson({
              'id': id,
              'file': 'trace',
              'created_at': '2026-12-20T09:30:00Z',
              'step_name': 'Étape $id',
              'total_distance': 10000,
            }),
          ),
      ];
      await open(
        t,
        finished.copyWith(
          callerParticipation: member.copyWith(stepJourneys: steps),
        ),
        summary: EventSummaryRequest(
          () async => EventSummary.fromJson({
            'participants': 1,
            'completedRiders': 1,
            'photos': 0,
            'steps': 2,
            'openRecordings': 0,
          }),
        ),
      );
      expect(find.text('Terminer mon trajet'), findsNothing);
      expect(find.text('Film souvenir'), findsOneWidget);
      expect(find.textContaining('km cumulés'), findsNothing);
      await t.tap(find.text('Mon bilan moto'));
      await t.pumpAndSettle();
      expect(find.text('Choisir une étape'), findsOneWidget);
      expect(find.text('Étape 5'), findsOneWidget);
      expect(find.text('Étape 7'), findsOneWidget);
      expect(requests, isEmpty);
    },
  );
}
