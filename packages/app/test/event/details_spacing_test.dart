import 'package:dio/dio.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';

import 'poll_fixture.dart';
import '../waitlist_test.dart' show fixture;

import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/widgets/details/status/event_scheduled_status.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:provider/provider.dart' show ListenableProvider;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hollybike/event/widgets/images/event_image_picker_modal.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/journey/service/journey_repository.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/screens/event_details_screen.dart';
import 'package:hollybike/event/group/group_directory.dart';
import 'package:hollybike/event/group/group_overview.dart';
import 'package:hollybike/event/widgets/participations/event_participation_modal.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_caller_participation_step_journey.dart';
import 'package:hollybike/event/types/participation/event_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/details/event_join_button.dart';
import 'package:hollybike/event/widgets/details/event_details_scroll_wrapper.dart';
import 'package:hollybike/event/bloc/events_bloc/events_event.dart';
import 'package:hollybike/event/bloc/events_bloc/events_state.dart';
import 'package:hollybike/event/bloc/events_bloc/user_events_bloc.dart';
import 'package:hollybike/event/fragments/profile_events.dart';
import 'package:hollybike/event/widgets/event_preview_card/event_preview_card.dart';
import 'package:hollybike/shared/utils/dates.dart';
import 'package:hollybike/event/widgets/details/event_participations_preview.dart';
import 'package:hollybike/event/widgets/details/status/event_details_status.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/ride_trail.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:hollybike/ui/widgets/slivers/pinned_tab_header.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/user_journey/widgets/user_journey_card.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/event/widgets/journey/journey_modal.dart';

import 'visual_helpers.dart';

class _Account extends Fake implements AuthBloc {
  _Account(PollAccount account)
    : state = AuthConnected(authSession: account.user!);
  @override
  final AuthState state;
  @override
  Stream<AuthState> get stream => const Stream.empty();
}

class _Journeys extends Fake implements JourneyRepository {}

class _Events extends Fake implements EventRepository {}

class _Images extends Fake implements ImageRepository {
  @override
  Future<PaginatedList<EventImage>> refreshMyEventImages(int id, int limit) =>
      refreshEventImages(id, limit);

  @override
  Future<PaginatedList<EventImage>> refreshEventImages(
    int id,
    int limit,
  ) async => PaginatedList(
    page: 0,
    totalPages: 0,
    perPage: limit,
    totalItems: 0,
    items: const [],
  );
}

class _Details extends Fake implements EventDetailsBloc {
  _Details(EventDetails details)
    : state = EventDetailsState(eventDetails: details);
  @override
  final EventDetailsState state;
  @override
  Stream<EventDetailsState> get stream => Stream.value(state);
  @override
  void add(EventDetailsEvent event) {}
}

class _ProfileEvents extends Fake implements UserEventsBloc {
  _ProfileEvents(this.state);
  @override
  final EventsState state;
  @override
  Stream<EventsState> get stream => Stream.value(state);
  @override
  void add(EventsEvent event) {}
}

class _Position extends Fake implements MyPositionBloc {
  @override
  final MyPositionState state;
  _Position([this.state = const MyPositionState()]);
  @override
  Stream<MyPositionState> get stream => const Stream.empty();
}

class _LiveApi extends Fake implements EventApi {
  @override
  Future<EventSummary> getSummary(int eventId) async => EventSummary.fromJson({
    'participants': 1,
    'completedRiders': 0,
    'steps': 0,
    'photos': 0,
    'openRecordings': 1,
    'finances': {'spent': 0},
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  final event = Event.empty().copyWith(
    id: 18,
    name: 'La dernière balade de l’année',
    startDate: DateTime.now().add(const Duration(days: 9)),
    description: 'Rendez-vous à Chambéry avec le plein fait. Sortie courte en direction du lac puis goûter collectif à Aix-les-Bains. Confirmation météo le matin même.',
  );
  exerciseDetails(event);
  exerciseFinishedDetails();
  exerciseGroupTab();

  for (final (width, scale, mode) in [
    (390.0, 1.0, ThemeMode.dark),
    (320.0, 1.8, ThemeMode.light),
  ]) {
    testWidgets('Préparation groupée d’un voyage · $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 920);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final account = PollAccount();
      final client = DioClient(authPersistence: account);
      addTearDown(client.dio.close);
      final library = OfflineLibrary(
        api: (_, [payload]) => throw UnimplementedError(),
        directory: () => throw UnimplementedError(),
        live: () async => false,
        session: account.user!.key,
      );
      addTearDown(library.dispose);
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: request.path == '/rider/maintenance'
                    ? {
                        'owner': 7,
                        'book': {
                          'bike': 1,
                          'name': 'Honda CB500F',
                          'revision': 1,
                          'meters': 12000,
                          'rows': [],
                        },
                      }
                    : {
                        ...fixture(),
                        'joined': true,
                        'people': null,
                        'bikes': null,
                        'waiting': 0,
                      },
              ),
            );
          },
        ),
      );
      final member = EventParticipation(
        user: MinimalUser.empty().copyWith(id: 7),
        isImagesPublic: false,
        role: EventRole.member,
        joinedDateTime: DateTime.now(),
        journey: null,
      );
      final details = EventDetails.empty().copyWith(
        event: event.copyWith(
          endDate: event.startDate.add(const Duration(days: 2)),
        ),
        callerParticipation: member.toEventCallerParticipation(),
        previewParticipants: [member],
        previewParticipantsCount: 6,
        currentJourney: const MinimalJourney(
          id: 17,
          file: 'https://test.invalid/journey',
          start: null,
          end: null,
          destination: null,
          totalDistance: 170000,
          minElevation: 230,
          maxElevation: 603,
          totalElevationGain: 450,
          totalElevationLoss: 450,
        ),
      );
      final key = await _renderDetails(
        tester,
        details,
        EventRepository(eventApi: _LiveApi()),
        mode,
        width,
        scale,
        client: client,
        auth: _Account(account),
        library: library,
      );
      expect(find.text('Prévoir le plein'), findsNothing);
      expect(find.text('Télécharger la sortie'), findsOneWidget);
      final checks = find.text('Points à vérifier');
      // Keep the tap clear of the pinned tabs on a large text scale.
      await Scrollable.ensureVisible(tester.element(checks), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(checks.hitTestable());
      await tester.pumpAndSettle();
      // The forecast also has a RideActions group on trips with a track.
      final group = find.ancestor(
        of: find.text('Prévoir le plein'),
        matching: find.byType(RideActions),
      );
      expect(group, findsOneWidget);
      for (final label in [
        'Honda CB500F',
        'Prévoir le plein',
        'Voyage de 3 jours',
        'Télécharger la sortie',
        'Tester l’intercom',
      ]) {
        expect(
          find.descendant(of: group, matching: find.text(label)),
          findsOneWidget,
        );
      }
      await capture(tester, key, 'preparation-${mode.name}');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Départ décalé après ouverture du calendrier · choix explicite', (
    tester,
  ) async {
    const session = (host: 'https://test.invalid', email: 'm', deviceId: 'aa');
    final key = 'calendar.${accountFolder(session)}.${event.id}';
    final earlier = event.startDate
        .subtract(const Duration(minutes: 30))
        .millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({key: earlier});
    final library = OfflineLibrary(
      api: (_, [payload]) => throw UnimplementedError(),
      directory: () => throw UnimplementedError(),
      live: () async => false,
      session: session,
    );
    addTearDown(library.dispose);
    final details = EventDetails.empty().copyWith(
      event: event.copyWith(status: EventStatusState.scheduled),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        home: ListenableProvider<OfflineLibrary?>.value(
          value: library,
          child: BlocProvider<EventDetailsBloc>.value(
            value: _Details(details),
            child: Scaffold(
              body: EventScheduledStatus(
                eventDetails: details,
                isLoading: false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Voir le nouvel horaire'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir le calendrier'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getInt(key), earlier);
    expect(find.text('Départ modifié'), findsOneWidget);
  });

  for (final status in EventStatusState.values) {
    testWidgets('Album vide sans participation · ${status.name}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 920);
      addTearDown(tester.view.reset);
      await _renderDetails(
        tester,
        EventDetails.empty().copyWith(event: event.copyWith(status: status)),
        EventRepository(eventApi: _FinishedApi()),
        ThemeMode.dark,
        390,
        1,
        landing: EventLanding.addPhotos,
      );
      await tester.pumpAndSettle();
      expect(find.byType(EventImagePickerModal), findsNothing);
      expect(find.text('Ajouter des photos'), findsNothing);
      expect(find.text('Aucune photo visible pour ce compte'), findsOneWidget);
      final open =
          status == EventStatusState.scheduled ||
          status == EventStatusState.now;
      expect(
        find.text('Voir les inscriptions'),
        open ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('Un bilan ouvre les souvenirs sans demander de photos', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 920);
    addTearDown(tester.view.reset);
    await _renderDetails(
      tester,
      EventDetails.empty().copyWith(
        event: event.copyWith(status: EventStatusState.finished),
      ),
      EventRepository(eventApi: _FinishedApi()),
      ThemeMode.light,
      390,
      1,
      landing: EventLanding.photos,
    );
    expect(find.byType(EventImagePickerModal), findsNothing);
    expect(
      tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index,
      EventDetailsTab.photos.index,
    );
  });

  testWidgets(
    'Les nouvelles participations partagent les photos avec l’association',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 870);
      addTearDown(tester.view.reset);
      final rider = EventParticipation(
        user: MinimalUser.empty(),
        role: EventRole.member,
        joinedDateTime: event.startDate,
        journey: null,
      );
      expect(rider.isImagesPublic, isTrue);
      final json = rider.toEventCallerParticipation().toJson()
        ..remove('isImagesPublic');
      final details = EventDetails.empty().copyWith(
        event: event.copyWith(status: EventStatusState.scheduled),
        callerParticipation: EventCallerParticipation.fromJson(json),
      );
      final overlay = GlobalKey();
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox).first);
      await tester.runAsync(() => precacheImage(event.imageProvider, context));
      await _renderDetails(
        tester,
        details,
        _Events(),
        ThemeMode.dark,
        390,
        1,
        landing: EventLanding.photos,
        overlayKey: overlay,
      );
      await tester.tap(find.text('Les miennes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tout le club'));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Enregistrer');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await capture(tester, overlay, 'visibilite-publique');
      await tester.tap(find.text('Inscrits uniquement').hitTestable());
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      Navigator.of(tester.element(find.text('Visibilité des photos'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajouter des photos').hitTestable());
      await tester.pumpAndSettle();
      final options = tester.widget<PhotoImportOptions>(
        find.byType(PhotoImportOptions),
      );
      expect(options.isImagesPublic, isTrue);
      await capture(tester, overlay, 'souvenirs-association');
    },
  );

  testWidgets(
    'Accueil et Les miennes ouvrent le nouvel import avec le partage coché',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 920);
      addTearDown(tester.view.reset);
      final rider = EventParticipation(
        user: MinimalUser.empty(),
        isImagesPublic: false,
        role: EventRole.member,
        joinedDateTime: event.startDate,
        journey: null,
      );
      final details = EventDetails.empty().copyWith(
        event: event.copyWith(status: EventStatusState.finished),
        callerParticipation: rider.toEventCallerParticipation(),
      );
      final overlay = GlobalKey();
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox).first);
      await tester.runAsync(() => precacheImage(event.imageProvider, context));
      await _renderDetails(
        tester,
        details,
        EventRepository(eventApi: _FinishedApi()),
        ThemeMode.dark,
        390,
        1,
        landing: EventLanding.addPhotos,
        overlayKey: overlay,
      );
      final modal = find.byType(EventImagePickerModal);
      final checkbox = find.descendant(
        of: modal,
        matching: find.byType(CheckboxListTile),
      );
      expect(modal, findsOneWidget);
      expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
      Navigator.of(tester.element(modal)).pop();
      await tester.pumpAndSettle();
      expect(modal, findsNothing);
      expect(
        tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index,
        EventDetailsTab.photos.index,
      );
      await tester.tap(find.text('Toutes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Les miennes'));
      await tester.pumpAndSettle();
      expect(find.text('Inscrits uniquement'), findsOneWidget);
      await tester.tap(find.text('Ajouter des photos').hitTestable());
      await tester.pumpAndSettle();
      final picker = tester.widget<ImagePickerModal>(
        find.byType(ImagePickerModal),
      );
      expect(picker.purpose, PhotoPurpose.memories);
      expect(find.text('Photos de la sortie'), findsOneWidget);
      final options = tester.widget<PhotoImportOptions>(
        find.byType(PhotoImportOptions),
      );
      expect(options.isImagesPublic, isFalse);
      expect(find.text('Galerie').hitTestable(), findsOneWidget);
      expect(find.text('Prendre une photo').hitTestable(), findsOneWidget);
      expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
      await capture(tester, overlay, 'souvenirs-les-miennes');
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
      await capture(tester, overlay, 'souvenirs-sans-position');
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
      expect(modal, findsNothing);
      expect(find.text('Inscrits uniquement'), findsOneWidget);
    },
  );

  for (final (width, scale, mode, recorded, failed) in [
    (411.0, 1.0, ThemeMode.dark, true, false),
    (360.0, 1.0, ThemeMode.light, false, false),
    (320.0, 1.6, ThemeMode.dark, false, true),
  ]) {
    testWidgets('Suivi de la sortie et état GPS à ${width}px', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 940);
      addTearDown(tester.view.reset);
      final rider = EventParticipation(
        user: MinimalUser.empty(),
        isImagesPublic: true,
        role: EventRole.organizer,
        joinedDateTime: event.startDate,
        journey: null,
      );
      final details = EventDetails.empty().copyWith(
        event: event.copyWith(
          name: 'Trajet 2',
          status: EventStatusState.now,
          startDate: DateTime(2026, 12, 17, 18, 45),
          description: null,
        ),
        previewParticipants: [rider],
        previewParticipantsCount: 1,
        callerParticipation: rider.toEventCallerParticipation().copyWith(
          hasRecordedPositions: recorded,
        ),
      );
      final gps = MyPositionState(
        eventId: event.id,
        status: failed ? MyPositionStatus.error : MyPositionStatus.success,
        isRunning: !failed,
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          darkTheme: HollyTheme.dark,
          themeMode: mode,
          home: MultiBlocProvider(
            providers: [
              RepositoryProvider<JourneyRepository>.value(value: _Journeys()),
              RepositoryProvider<ImageRepository>.value(value: _Images()),
              RepositoryProvider.value(
                value: EventRepository(eventApi: _LiveApi()),
              ),
              BlocProvider<EventDetailsBloc>.value(value: _Details(details)),
              BlocProvider<MyPositionBloc>.value(value: _Position(gps)),
            ],
            child: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 940),
                padding: const EdgeInsets.only(top: 42, bottom: 24),
                viewPadding: const EdgeInsets.only(top: 42, bottom: 24),
                textScaler: TextScaler.linear(scale),
              ),
              child: RepaintBoundary(
                key: key,
                child: EventDetailsScreen(
                  event: details.event.toMinimalEvent(),
                  animate: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 700));
      expect(
        find.text('Terminer mon trajet'),
        recorded ? findsOneWidget : findsNothing,
      );
      final waiting = find.textContaining('En attente de position');
      expect(waiting, recorded || failed ? findsNothing : findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(RideSwitch),
          matching: failed
              ? find.text('Suivi GPS indisponible')
              : recorded
              ? find.text('Partage limité à l’échéance indiquée dans Groupe')
              : waiting,
        ),
        findsOneWidget,
      );
      expect(find.text('Enregistrements ouverts'), findsOneWidget);
      expect(find.text(formatEventMoney(0)), findsOneWidget);
      expect(find.text('Budget'), findsNothing);
      await capture(tester, key, 'suivi-${mode.name}-${width.round()}');
      if (failed) {
        final retry = find.text('Suivi GPS indisponible');
        await tester.tap(retry);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Partager votre position ?'), findsOneWidget);
        await tester.tap(find.text('Annuler'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Partager votre position ?'), findsNothing);
        expect(
          tester.widget<RideSwitch>(find.byType(RideSwitch)).value,
          isFalse,
        );
      }
    });
  }

  for (final count in [3, 8]) {
    testWidgets('Profil · mois sous les onglets avec $count sorties', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(411, 920);
      addTearDown(tester.view.reset);
      final outer = ScrollController();
      addTearDown(outer.dispose);
      final december = DateTime(DateTime.now().year + 1, 12, 17);
      final january = DateTime(december.year + 1, 1, 17);
      final events = List.generate(
        count,
        (id) => event.toMinimalEvent().copyWith(
          id: id,
          startDate: id < 3 ? december : january,
        ),
      );
      const bottomBar = SizedBox(height: 124);
      final userEvents = _ProfileEvents(
        EventsState(
          events: events,
          status: EventStatus.success,
          hasMore: false,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            extendBody: true,
            bottomNavigationBar: bottomBar,
            body: MultiBlocProvider(
              providers: [
                BlocProvider<MyPositionBloc>.value(value: _Position()),
                BlocProvider<UserEventsBloc>.value(value: userEvents),
              ],
              child: NestedScrollView(
                controller: outer,
                headerSliverBuilder: (_, _) => const [
                  SliverToBoxAdapter(child: SizedBox(height: 220)),
                  PinnedTabHeader(topInset: 54, child: Text('Onglets')),
                ],
                body: ProfileEvents(
                  isMe: true,
                  username: 'Camille',
                  scrollController: outer,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final inner = tester
          .state<NestedScrollViewState>(find.byType(NestedScrollView))
          .innerController;
      final viewport = find.descendant(
        of: find.byType(ProfileEvents),
        matching: find.byType(CustomScrollView),
      );
      void checkMonth(DateTime date) {
        final tabs = tester.getRect(find.text('Onglets'));
        final month = tester.getRect(find.text(getMonthWithDistantYear(date)));
        final art = tester.getRect(
          find.byWidgetPredicate(
            (w) => w is RideTrail && w.month == date.month,
          ),
        );
        expect(tabs.top, greaterThanOrEqualTo(54));
        expect(
          tester.getTopLeft(viewport).dy,
          greaterThanOrEqualTo(tabs.bottom),
        );
        expect(month.top, greaterThan(tabs.bottom));
        expect(art.top, greaterThan(tabs.bottom));
        expect(art.center.dy, closeTo(month.center.dy, 1));
      }

      for (final offset in [0.0, 200.0, 220.0]) {
        outer.jumpTo(offset);
        await tester.pumpAndSettle();
        checkMonth(december);
      }
      if (count == 3) {
        expect(inner.position.maxScrollExtent, 0);
        final label = find.text(getMonthWithDistantYear(december));
        final first = tester.getTopLeft(find.byType(EventPreviewCard).first);
        expect(first.dy, greaterThan(tester.getBottomLeft(label).dy));
      } else {
        inner.jumpTo(120);
        await tester.pumpAndSettle();
        checkMonth(december);
        inner.jumpTo(inner.position.maxScrollExtent);
        await tester.pumpAndSettle();
        checkMonth(january);
        expect(
          tester.getBottomLeft(find.byType(EventPreviewCard).last).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byWidget(bottomBar)).dy),
        );
      }
    });
  }

  testWidgets(
    'Carte · masquer et restaurer les onglets ajuste la place disponible',
    (tester) async {
      final hidden = ValueNotifier(false);
      addTearDown(hidden.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: NestedScrollView(
            headerSliverBuilder: (_, _) => [
              ValueListenableBuilder<bool>(
                valueListenable: hidden,
                builder: (_, hide, _) => PinnedTabHeader(
                  topInset: 102,
                  hidden: hide,
                  child: const Text('Onglets'),
                ),
              ),
            ],
            body: const EventDetailsTabScrollWrapper(
              scrollViewKey: 'map',
              child: Text('Carte'),
            ),
          ),
        ),
      );
      final map = find.text('Carte');
      final initial = tester.getTopLeft(map).dy;
      hidden.value = true;
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(map).dy, inExclusiveRange(102, initial));
      expect(find.text('Onglets').hitTestable(), findsNothing);
      hidden.value = false;
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(map).dy, initial);
    },
  );
}

void exerciseDetails(
  Event event, {
  Future<void> Function(WidgetTester)? prepare,
  String? previewImage,
}) {
  for (final (width, scale, mode, joined) in [
    (411.0, 1.0, ThemeMode.dark, true),
    (360.0, 1.0, ThemeMode.light, true),
    (320.0, 1.6, ThemeMode.dark, true),
    (320.0, 2.0, ThemeMode.light, false),
    (600.0, 1.0, ThemeMode.dark, false),
  ]) {
    testWidgets('Fiche ${mode.name} ${width}px texte ×$scale', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 920);
      addTearDown(tester.view.reset);
      await prepare?.call(tester);
      if (event.image == null) {
        await tester.pumpWidget(const MaterialApp(home: SizedBox()));
        final context = tester.element(find.byType(SizedBox).first);
        await tester.runAsync(
          () => Future.wait([
            precacheImage(event.imageProvider, context),
            precacheImage(
              const AssetImage('assets/images/placeholder_profile_picture.jpg'),
              context,
            ),
          ]),
        );
      }
      final people = List.generate(
        4,
        (i) => EventParticipation(
          user: MinimalUser.empty().copyWith(id: i + 1),
          isImagesPublic: false,
          role: EventRole.member,
          joinedDateTime: event.startDate.subtract(const Duration(days: 12)),
          journey: null,
        ),
      );
      final details = EventDetails.empty().copyWith(
        event: event,
        currentStepId: 31,
        journeySteps: [
          EventJourneyStep(
            id: 31,
            journeyId: 17,
            name: 'Au fil du Bourget',
            position: 1,
            isCurrent: true,
            journey: MinimalJourney(
              id: 17,
              file: null,
              start: null,
              end: null,
              destination: null,
              totalDistance: 28000,
              minElevation: 230,
              maxElevation: 603,
              totalElevationGain: 450,
              totalElevationLoss: 450,
              previewImage: previewImage,
            ),
          ),
        ],
        previewParticipants: people,
        previewParticipantsCount: 9,
        callerParticipation: joined
            ? people.first.toEventCallerParticipation()
            : null,
      );
      final key = await _renderDetails(
        tester,
        details,
        _Events(),
        mode,
        width,
        scale,
      );
      final action = tester.getRect(find.byType(EventJoinButton));
      final preview = tester.getRect(find.byType(EventParticipationsPreview));
      final card = tester.getRect(find.byType(EventDetailsStatusBadge));
      final tabs = tester.getRect(find.byType(GlassTabBar));
      expect(action.right, card.right);
      expect(preview.left, card.left);
      expect(card.left, 16);
      expect(card.top - tabs.bottom, greaterThanOrEqualTo(8));
      if (scale == 1) {
        expect(action.center.dy, preview.center.dy);
        expect(action.left - preview.right, 12);
      } else {
        expect(action.top - preview.bottom, 12);
      }
      expect(find.byIcon(Icons.explore_rounded).hitTestable(), findsOneWidget);
      expect(find.text('Signaler cette sortie'), findsNothing);
      final actions = find.byTooltip('Actions de la sortie').hitTestable();
      expect(actions, findsOneWidget);
      await capture(tester, key, 'details-${mode.name}-${width.round()}');
      await tester.tap(actions);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Signaler cette sortie').hitTestable(), findsOneWidget);
      await tester.tapAt(const Offset(20, 700));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Signaler cette sortie'), findsNothing);

      if (!joined) return;
      await tester.tap(find.byIcon(Icons.photo_library_rounded));
      await tester.pumpAndSettle();
      final outer = tester
          .widget<NestedScrollView>(find.byType(NestedScrollView))
          .controller!;
      outer.jumpTo(outer.position.maxScrollExtent - 72);
      await tester.pumpAndSettle();
      final partial = tester.getRect(find.byType(GlassTabBar));
      await capture(
        tester,
        key,
        'photos-partial-${mode.name}-${width.round()}',
      );
      final addPhotos = find.text('Ajouter des photos');
      expect(find.text('Ajouter'), findsNothing);
      expect(addPhotos, findsOneWidget);
      expect(tester.getTopLeft(addPhotos).dy, greaterThan(partial.bottom));
      outer.jumpTo(outer.position.maxScrollExtent);
      await tester.pumpAndSettle();

      await capture(tester, key, 'photos-pinned-${mode.name}-${width.round()}');
      final pinned = tester.getRect(find.byType(GlassTabBar));
      expect(pinned.top, partial.top);
      expect(
        pinned.top,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.byIcon(Icons.arrow_back)).dy,
        ),
      );
      expect(
        tester.getTopLeft(find.text('0 photos')).dy,
        greaterThan(pinned.bottom),
      );
      expect(tester.getTopLeft(addPhotos).dy, greaterThan(pinned.bottom));
      expect(addPhotos.hitTestable(), findsOneWidget);
      expect(find.text('Ajouter'), findsNothing);
      await tester.tap(find.byIcon(Icons.info_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pump(const Duration(milliseconds: 320));
      expect(
        tester.getTopLeft(find.byType(EventDetailsStatusBadge)).dy,
        greaterThan(pinned.bottom),
      );
      await tester.dragFrom(Offset(width / 2, 650), const Offset(0, -180));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getRect(find.byType(GlassTabBar)), pinned);
      expect(
        find.byIcon(Icons.photo_library_rounded).hitTestable(),
        findsOneWidget,
      );
      await capture(
        tester,
        key,
        'infos-scrolled-${mode.name}-${width.round()}',
      );
      expect(tester.takeException(), isNull);
    });
  }
}

Future<GlobalKey> _renderDetails(
  WidgetTester tester,
  EventDetails details,
  EventRepository repository,
  ThemeMode mode,
  double width,
  double scale, {
  EventLanding landing = EventLanding.info,
  GlobalKey? overlayKey,
  DioClient? client,
  AuthBloc? auth,
  OfflineLibrary? library,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: overlayKey == null
          ? null
          : (_, child) => RepaintBoundary(key: overlayKey, child: child),
      theme: HollyTheme.light,
      darkTheme: HollyTheme.dark,
      themeMode: mode,
      home: MultiBlocProvider(
        providers: [
          if (client != null)
            RepositoryProvider<DioClient>.value(value: client),
          if (auth != null) BlocProvider<AuthBloc>.value(value: auth),
          if (library != null)
            ListenableProvider<OfflineLibrary?>.value(value: library),
          RepositoryProvider<JourneyRepository>.value(value: _Journeys()),
          RepositoryProvider<ImageRepository>.value(value: _Images()),
          RepositoryProvider<EventRepository>.value(value: repository),
          BlocProvider<EventDetailsBloc>.value(value: _Details(details)),
          BlocProvider<MyPositionBloc>.value(value: _Position()),
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 920),
            viewPadding: const EdgeInsets.only(top: 42, bottom: 24),
            padding: const EdgeInsets.only(top: 42, bottom: 24),
            textScaler: TextScaler.linear(scale),
          ),
          child: RepaintBoundary(
            key: key,
            child: EventDetailsScreen(
              event: details.event.toMinimalEvent(),
              animate: false,
              landing: landing,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 300));
  expect(tester.takeException(), isNull);
  return key;
}

class _FinishedApi extends Fake implements EventApi {
  int reads = 0;
  @override
  Future<EventSummary> getSummary(int eventId) async {
    reads++;
    return _load();
  }

  EventSummary _load() => EventSummary.fromJson({
    'participants': 12,
    'completedRiders': 11,
    'steps': 2,
    'photos': 8,
    'openRecordings': 0,
    'plannedMeters': 64200,
    'elevationGainMeters': 1473,
    'recordedMeters': 697700,
    'recordedSeconds': 75304,
    'finances': {'spent': 26520, 'budget': 276},
  });
}

void exerciseFinishedDetails({
  Future<void> Function(WidgetTester)? prepare,
  String? previewImage,
}) {
  for (final (width, scale, mode) in [
    (411.0, 1.0, ThemeMode.dark),
    (411.0, 1.0, ThemeMode.light),
    (320.0, 2.0, ThemeMode.light),
  ]) {
    testWidgets('Bilan et étapes ${mode.name} ${width}px texte ×$scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 920);
      addTearDown(tester.view.reset);
      final event = Event.empty().copyWith(
        id: 33,
        status: EventStatusState.finished,
        name: 'Lac du Bourget • Les balcons de Savoie',
        startDate: DateTime(2026, 10, 10, 9),
        description: 'Départ du port d’Aix-les-Bains. Tour du lac par le col du Chat, puis montée au belvédère de la Chambotte.',
      );
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox).first);
      await tester.runAsync(
        () => Future.wait([
          precacheImage(event.imageProvider, context),
          precacheImage(
            const AssetImage('assets/images/placeholder_profile_picture.jpg'),
            context,
          ),
        ]),
      );
      await prepare?.call(tester);
      const destination = Position(
        latitude: 45.7,
        longitude: 5.9,
        altitude: 230,
        placeName: null,
        placeType: 'unknown',
        cityName: 'Aix-les-Bains',
        countryName: 'France',
        countyName: 'Savoie',
        stateName: null,
      );
      final lake = MinimalJourney(
        id: 17,
        file: null,
        start: destination,
        end: destination,
        destination: destination,
        totalDistance: 58586,
        minElevation: 230,
        maxElevation: 603,
        totalElevationGain: 1080,
        totalElevationLoss: 1080,
        previewImage: previewImage,
        previewImageLight: previewImage == null ? null : '$previewImage-light',
      );
      final details = EventDetails.empty().copyWith(
        event: event,
        currentStepId: 32,
        currentJourney: lake,
        journeySteps: [
          EventJourneyStep(
            id: 32,
            journeyId: 18,
            name: 'Belvédère de la Chambotte',
            position: 2,
            isCurrent: true,
            journey: lake.copyWith(
              id: 18,
              totalDistance: 5614,
              totalElevationGain: 393,
              totalElevationLoss: null,
              previewImage: null,
              previewImageLight: null,
            ),
          ),
          EventJourneyStep(
            id: 31,
            journeyId: 17,
            name: 'Tour du lac du Bourget',
            position: 1,
            isCurrent: false,
            journey: lake,
          ),
        ],
        previewParticipants: List.generate(
          4,
          (i) => EventParticipation(
            user: MinimalUser.empty().copyWith(id: i + 1),
            isImagesPublic: false,
            role: EventRole.member,
            joinedDateTime: event.startDate,
            journey: null,
          ),
        ),
        previewParticipantsCount: 12,
      );
      final key = await _renderDetails(
        tester,
        details,
        EventRepository(eventApi: _FinishedApi()),
        mode,
        width,
        scale,
      );
      final name = '${mode.name}-${width.round()}';
      expect(find.byType(EventDetailsStatusBadge), findsNothing);
      expect(find.text('MÉTÉO'), findsNothing);
      expect(find.text('Actuelle'), findsNothing);
      expect(find.text('64,2 km'), findsOneWidget);
      expect(find.text('Budget dépassé de'), findsNothing);
      expect(find.text('Participants avec un trajet'), findsNothing);
      expect(find.text('Bilan du groupe'), findsOneWidget);
      expect(find.text('Film souvenir'), findsNothing);
      expect(find.text('Ajouter des photos'), findsNothing);
      await capture(tester, key, 'recap-$name');
      if (scale > 1) return;
      expect(find.text('Souvenirs'), findsOneWidget);
      final stages = find.text('2 étapes');
      await tester.tap(stages);
      await tester.pumpAndSettle();
      final top = tester.getBottomLeft(find.byType(GlassTabBar)).dy;
      final heading = tester.getTopLeft(find.text('ITINÉRAIRE')).dy;
      await capture(tester, key, 'route-$name');
      expect(heading, greaterThanOrEqualTo(top));
      expect(heading, lessThan(620));
      expect(find.text('Voir sur la carte').hitTestable(), findsOneWidget);
      expect(find.text('Descente'), findsOneWidget);
      final second = find.text('Belvédère de la Chambotte');
      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(find.text('Voir sur la carte'), findsNWidgets(2));
      expect(find.text('Descente'), findsOneWidget);
      await tester.tap(find.text('Tour du lac du Bourget'));
      await tester.pumpAndSettle();
      expect(find.text('Descente'), findsNothing);
      expect(find.text('393 m'), findsOneWidget);
      await tester.tap(find.text('Détails'));
      await tester.pumpAndSettle();
      expect(find.byType(JourneyModal), findsOneWidget);
      Navigator.of(tester.element(find.byType(JourneyModal))).pop();
      await tester.pumpAndSettle();
      Future<void> tapVisible(String label) async {
        final action = find.text(label);
        if (action.hitTestable().evaluate().isEmpty) {
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
        }
        await tester.tap(action);
        await tester.pumpAndSettle();
      }

      await tester.ensureVisible(find.text('Bilan de la sortie'));
      await tester.pumpAndSettle();
      await tapVisible('Bilan du groupe');
      expect(find.byType(GroupOverview), findsOneWidget);
      await tapVisible('Participants avec un trajet');
      await tapVisible('Budget dépassé de');
      await capture(tester, key, 'breakdown-$name');
      expect(find.text('697,7 km'), findsOneWidget);
      expect(find.text(formatEventMoney(-26244)), findsOneWidget);
      await tapVisible('8 photos');
      expect(find.text('0 photos').hitTestable(), findsOneWidget);
    });
  }
}

void exerciseGroupTab() {
  for (final (width, scale, mode, joined) in [
    (390.0, 1.0, ThemeMode.light, true),
    (390.0, 1.0, ThemeMode.dark, false),
    (320.0, 2.0, ThemeMode.light, true),
  ]) {
    testWidgets('Groupe après la sortie · ${mode.name} · ${width}px', (
      tester,
    ) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 920);
      addTearDown(tester.view.reset);
      final event = Event.empty().copyWith(
        id: 33,
        status: EventStatusState.finished,
        name: 'Le brunch des vignobles · Démo',
        owner: MinimalUser.empty().copyWith(id: 1, username: 'Camille Martin'),
        startDate: DateTime(2026, 12, 20, 9, 30),
      );
      const names = [
        'Camille Martin',
        'Alexis Perrin',
        'Lou Laurent',
        'Nora Petit',
      ];
      final trace = UserJourney.fromJson({
        'id': 42,
        'file': 'trace',
        'created_at': '2026-12-20T09:30:00Z',
        'total_distance': 56300,
      });
      final members = [
        for (final (index, name) in names.indexed)
          EventParticipation(
            user: MinimalUser.empty().copyWith(id: index + 1, username: name),
            isImagesPublic: false,
            role: index == 0 ? EventRole.organizer : EventRole.member,
            joinedDateTime: event.startDate,
            journey: null,
            stepJourneys: [
              if (index == 2)
                EventCallerParticipationStepJourney(
                  stepId: 7,
                  journey: trace,
                  hasRecordedPositions: false,
                ),
            ],
          ),
      ];
      final details = EventDetails.empty().copyWith(
        event: event,
        callerParticipation: joined
            ? members[1].toEventCallerParticipation()
            : null,
        previewParticipants: members,
        previewParticipantsCount: 12,
      );
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox).first);
      await tester.runAsync(
        () => Future.wait([
          precacheImage(event.imageProvider, context),
          precacheImage(
            const AssetImage('assets/images/placeholder_profile_picture.jpg'),
            context,
          ),
        ]),
      );
      final api = _FinishedApi();
      final key = await _renderDetails(
        tester,
        details,
        EventRepository(eventApi: api),
        mode,
        width,
        scale,
        landing: mode == ThemeMode.dark
            ? EventLanding.group
            : EventLanding.info,
      );
      expect(api.reads, 1);
      if (mode != ThemeMode.dark) {
        expect(find.text('Film souvenir'), findsOneWidget);
        expect(find.text('Bilan du groupe'), findsOneWidget);
        expect(find.text('Participants avec un trajet'), findsNothing);
        expect(find.text('Trajet synchronisé'), findsNothing);
        expect(find.text('Carte de mon trajet'), findsNothing);
        if (scale == 1) {
          await tester.tap(find.text('Ajouter des photos'));
          await tester.pumpAndSettle();
          final picker = find.byType(EventImagePickerModal);
          expect(
            tester.widget<EventImagePickerModal>(picker).isImagesPublic,
            isFalse,
          );
          Navigator.of(tester.element(picker)).pop();
          await tester.pumpAndSettle();
        }
        await tester.tap(
          find.descendant(
            of: find.byType(GlassTabBar),
            matching: find.byIcon(Icons.groups_rounded),
          ),
        );
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      expect(find.byType(GroupOverview), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(GroupOverview)).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(GlassTabBar)).dy),
      );
      expect(find.text('12 participants'), findsOneWidget);
      expect(find.text('11 sur 12'), findsOneWidget);
      expect(find.text('Budget dépassé de'), findsOneWidget);
      expect(
        find.text('Film souvenir'),
        joined ? findsOneWidget : findsNothing,
      );
      expect(
        find.text(scale > 1 ? 'Mes frais' : 'Mes remboursements'),
        joined ? findsOneWidget : findsNothing,
      );
      expect(find.text('Vous'), joined ? findsOneWidget : findsNothing);
      expect(find.text('Participer à la sortie'), findsNothing);
      expect(
        api.reads,
        1,
        reason: 'One summary shared by the overview and group',
      );
      await capture(
        tester,
        key,
        'group-finished-${mode.name}-${width.round()}',
      );
      final directory = find.byType(GroupDirectory);
      final person = find.descendant(
        of: directory,
        matching: find.text(names[2]),
      );
      await tester.ensureVisible(person);
      await tester.pumpAndSettle();
      expect(person.hitTestable(), findsOneWidget);
      await capture(tester, key, 'group-riders-${mode.name}-${width.round()}');
      if (scale > 1) return;
      await tester.tap(person);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(EventParticipationModal), findsOneWidget);
      final card = tester.widget<UserJourneyCard>(
        find.descendant(
          of: find.byType(EventParticipationModal),
          matching: find.byType(UserJourneyCard),
        ),
      );
      expect(card.journey, trace);
      expect(card.eventStepId, 7);
      Navigator.of(tester.element(find.byType(EventParticipationModal))).pop();
      await tester.pumpAndSettle();
      final photos = find.descendant(
        of: find.byType(GroupShortcuts),
        matching: find.text('8 photos'),
      );
      await tester.ensureVisible(photos);
      await tester.pumpAndSettle();
      await tester.tap(photos);
      await tester.pumpAndSettle();
      expect(find.text('0 photos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
