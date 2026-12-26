import 'dart:async';
import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/details/event_details_actions_menu.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/positions/background/background_location_facade.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_event.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';

class _Tracker extends BackgroundLocationFacade {
  bool running = true;
  int stops = 0;
  bool fail = false;
  Completer<void>? saving;

  @override
  Future<bool> isTrackingRunning() async => running;
  @override
  Future<void> stop() async {
    stops++;
    await saving?.future;
    if (fail) throw StateError('GPS');
    running = false;
  }
}

class _Api extends Fake implements EventApi {
  final left = <int>[];
  bool offline = false;
  @override
  Future<void> leaveEvent(int eventId) async {
    left.add(eventId);
    if (offline) throw const SocketException('hors ligne');
  }

  @override
  Future<EventDetails> getEventDetails(int id) async {
    final details = EventDetails.empty();
    return details.copyWith(
      event: details.event.copyWith(id: id, name: 'Le tour du lac'),
      previewParticipantsCount: 2,
      callerParticipation: EventCallerParticipation(
        userId: 7,
        role: EventRole.member,
        joinedDateTime: DateTime(2026),
        journey: null,
        hasRecordedPositions: true,
      ),
    );
  }
}

class _Participations extends Fake implements EventParticipationRepository {}

class _Persistence extends Fake implements AuthPersistence {}

class _Auth extends Fake implements AuthBloc {
  _Auth(AuthSession session) : state = AuthConnected(authSession: session);
  @override
  final AuthState state;
  @override
  Stream<AuthState> get stream => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late _Tracker tracker;
  late MyPositionBloc gps;
  late _Api api;
  late EventDetailsBloc details;
  late List<EventDetailsState> results;

  MyPositionBloc trackingBloc(EventRepository events, int id) {
    SharedPreferences.setMockInitialValues({'tracking_event_id': id});
    tracker = _Tracker();
    return MyPositionBloc(
      eventRepository: events,
      locationFacade: tracker,
      authPersistence: _Persistence(),
    )..add(SubscribeToMyPositionUpdates());
  }

  Future<void> open(WidgetTester t, {int tracking = 42}) async {
    api = _Api();
    final events = EventRepository(eventApi: api);
    gps = trackingBloc(events, tracking);
    details = EventDetailsBloc(
      eventRepository: events,
      eventParticipationRepository: _Participations(),
      eventId: 42,
    )..add(SubscribeToEvent());
    results = [];
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 760);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => gps, lazy: false),
            BlocProvider(create: (_) => details, lazy: false),
          ],
          child: BlocListener<EventDetailsBloc, EventDetailsState>(
            listener: (_, state) => results.add(state),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: HollyTheme.dark,
              home: Scaffold(
                body: Center(
                  child: EventDetailsActionsMenu(
                    eventId: 42,
                    eventName: 'Le tour du lac',
                    status: EventStatusState.now,
                    isOwner: false,
                    isJoined: true,
                    isOrganizer: false,
                    hasImage: false,
                    onEdit: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await events.fetchEventDetails(42);
    await t.pumpAndSettle();
    expect(gps.state.eventId, tracking);
    await t.tap(find.byTooltip('Actions de la sortie'));
    await t.pumpAndSettle();
    await t.tap(find.text('Me désinscrire'));
    await t.pumpAndSettle();
    expect(find.text('Me désinscrire de « Le tour du lac » ?'), findsOneWidget);
    if (tracking == 42) await capture(t, key, 'desinscription');
  }

  testWidgets('Annuler ne touche ni au partage ni à la participation', (
    t,
  ) async {
    await open(t);
    await t.tap(find.text('Rester inscrit'));
    await t.pumpAndSettle();
    expect(api.left, isEmpty);
    expect(tracker.stops, 0);
  });

  for (final offline in [true, false]) {
    testWidgets('Quitter B conserve le suivi de A · hors ligne $offline', (
      t,
    ) async {
      await open(t, tracking: 11);
      api.offline = offline;
      expect(find.textContaining('autre balade continuera'), findsOneWidget);
      await t.tap(find.text('Me désinscrire'));
      await t.pumpAndSettle();
      expect(api.left, [42]);
      expect(details.state.eventDetails!.isParticipating, offline);
      expect(await gps.stopSharing(42), isFalse);
      expect(tracker.stops, 0);
      expect(gps.state.eventId, 11);
      expect(gps.state.isRunning, isTrue);
    });

    testWidgets(
      'Le GPS est sauvegardé avant la désinscription · hors ligne $offline',
      (t) async {
        await open(t);
        api.offline = offline;
        tracker.saving = Completer<void>();
        await t.tap(find.text('Me désinscrire'));
        await t.pumpAndSettle();
        expect(tracker.stops, 1);
        expect(api.left, isEmpty);
        tracker.saving!.complete();
        await t.pumpAndSettle();
        expect(api.left, [42]);
        expect(gps.state.isRunning, isFalse);
        final message = offline
            ? results.whereType<EventOperationFailure>().single.errorMessage
            : results.whereType<EventOperationSuccess>().single.successMessage;
        expect(message, contains('Partage arrêté'));
        expect(
          message,
          contains(
            offline
                ? 'Désinscription non confirmée'
                : 'Désinscription confirmée',
          ),
        );
        expect(details.state.eventDetails!.isParticipating, offline);
      },
    );
  }

  testWidgets('Arrêt refusé, on conserve le suivi et on ne quitte pas', (
    t,
  ) async {
    await open(t);
    tracker.fail = true;
    await t.tap(find.text('Me désinscrire'));
    await t.pumpAndSettle();
    expect(api.left, isEmpty);
    expect(gps.state, isA<MyPositionFailure>());
    expect(gps.state.eventId, 42);
    expect(gps.state.isRunning, isTrue);
    expect(find.textContaining('Désinscription annulée'), findsOneWidget);
  });

  testWidgets(
    'La reprise reste visible uniquement sur la session qui possède le journal',
    (t) async {
      gps = trackingBloc(EventRepository(eventApi: _Api()), 42);
      AuthSession account(String email) => AuthSession(
        host: 'https://club.example.invalid',
        email: email,
        deviceId: email,
        token: '',
        refreshToken: '',
      );
      final a = account('a'), b = account('b');
      OfflineLibrary shelf(AuthSession session) => OfflineLibrary(
        session: session.key,
        api: (_, [data]) => throw UnimplementedError(),
        directory: () => throw UnimplementedError(),
        live: () async => false,
      )..ready = true;
      final original = shelf(a)
        ..recordings.add(
          Recording(File('gps-42.open'), {
            'shared': true,
            'event': 42,
            'name': 'Ma balade',
          }, []),
        );
      final other = shelf(b);
      addTearDown(original.dispose);
      addTearDown(other.dispose);
      Future<void> show(AuthSession session, OfflineLibrary library) async {
        await t.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider<AuthBloc>.value(value: _Auth(session)),
              BlocProvider(create: (_) => gps),
              ListenableProvider<OfflineLibrary?>.value(value: library),
            ],
            child: const MaterialApp(home: Scaffold(body: ResumeRideBar())),
          ),
        );
        await t.pumpAndSettle();
      }

      await show(a, original);
      expect(find.textContaining('Ma balade'), findsOneWidget);
      await show(b, original);
      expect(find.textContaining('Ma balade'), findsNothing);
      await show(b, other);
      expect(find.textContaining('Reprendre'), findsNothing);
      await gps.stopSharing(42);
      await show(a, original);
      expect(find.text('Reprendre le trajet · Ma balade'), findsOneWidget);
    },
  );
}
