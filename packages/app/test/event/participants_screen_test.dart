import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/bloc/event_candidates_bloc/event_candidates_bloc.dart';
import 'package:hollybike/event/bloc/event_candidates_bloc/event_candidates_event.dart';
import 'package:hollybike/event/bloc/event_candidates_bloc/event_candidates_state.dart';
import 'package:hollybike/event/screens/participations/event_candidates_screen.dart';
import 'package:hollybike/event/types/participation/event_candidate.dart';
import 'package:hollybike/event/bloc/event_participations_bloc/event_participations_bloc.dart';
import 'package:hollybike/event/bloc/event_participations_bloc/event_participations_event.dart';
import 'package:hollybike/event/bloc/event_participations_bloc/event_participations_state.dart';
import 'package:hollybike/event/screens/participations/event_participations_screen.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/services/participation/event_participation_api.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/participation/event_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/shared/widgets/profile_pictures/default_profile_picture.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

class _Events extends Fake implements EventRepository {
  @override
  void onParticipantRemoved(int userId, int eventId) {}
}

class _Api extends Fake implements EventParticipationsApi {
  final candidates = [
    const EventCandidate(id: 1, username: 'Camille Roche', isOwner: false),
    const EventCandidate(
      id: 2,
      username: 'Aïcha Diallo',
      isOwner: false,
      eventRole: EventRole.member,
    ),
  ];

  @override
  Future<PaginatedList<EventCandidate>> getCandidates(
    int eventId,
    int page,
    int eventsPerPage,
    String? search,
  ) async {
    return PaginatedList(
      page: page,
      perPage: eventsPerPage,
      totalItems: candidates.length,
      totalPages: (candidates.length / eventsPerPage).ceil(),
      items: candidates.skip(page * eventsPerPage).take(eventsPerPage).toList(),
    );
  }

  final pages = <int>[];
  static const names = [
    'Camille Roche',
    'Patrick Faure',
    'Julien Morel',
    'Aïcha Diallo',
    'Hugo Tran',
    'Lou Martin',
    'Loïc',
    'Malik Dion',
    'Inès Rahmani',
    'Camille Dupont',
    'Yanis Benali',
    'Bastien Roy',
    'Maya Nguyen',
    'Alex Garcia',
    'Sam Durand',
    'Élodie Perrin',
  ];
  final members = [
    for (final (index, name) in names.indexed)
      EventParticipation(
        user: MinimalUser.empty().copyWith(id: index + 1, username: name),
        role: index == 3 || index == 6 ? EventRole.organizer : EventRole.member,
        joinedDateTime: DateTime.utc(2026, 12, 12),
        journey: null,
      ),
  ];

  @override
  Future<PaginatedList<EventParticipation>> getParticipations(
    int eventId,
    int page,
    int eventsPerPage,
  ) async {
    pages.add(page);
    return PaginatedList(
      page: page,
      perPage: eventsPerPage,
      totalItems: members.length,
      totalPages: (members.length / eventsPerPage).ceil(),
      items: members.skip(page * eventsPerPage).take(eventsPerPage).toList(),
    );
  }

  @override
  Future<void> promoteParticipant(int eventId, int userId) async {}

  @override
  Future<void> removeParticipant(int eventId, int userId) async {
    members.removeWhere((member) => member.user.id == userId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  EventParticipationBloc createBloc(_Api api) => EventParticipationBloc(
    eventId: 7,
    eventParticipationsRepository: EventParticipationRepository(
      eventParticipationsApi: api,
    ),
    eventRepository: _Events(),
  )..add(SubscribeToEventParticipations());

  test('leaving the list ends the refresh listener without an error', () async {
    final bloc = createBloc(_Api());
    final waiting = bloc.firstWhenNotLoading;
    await bloc.close();
    expect(await waiting, same(bloc.state));
  });

  test('a full final page of candidates has no load more action', () async {
    final api = _Api();
    final bloc = EventCandidatesBloc(
      eventId: 7,
      eventParticipationsRepository: EventParticipationRepository(
        eventParticipationsApi: api,
      ),
      eventRepository: _Events(),
    );
    addTearDown(bloc.close);
    for (var id = 3; id <= bloc.numberOfCandidatesPerRequest; id++) {
      api.candidates.add(
        EventCandidate(id: id, username: 'Membre $id', isOwner: false),
      );
    }
    bloc.add(RefreshEventCandidates(eventId: 7));
    final page = await bloc.stream.firstWhere(
      (s) => s is EventCandidatesPageLoadSuccess,
    );
    expect(page.hasMore, isFalse);
  });

  test('a successful promotion keeps pagination available', () async {
    final api = _Api();
    final bloc = createBloc(api);
    addTearDown(bloc.close);
    bloc.add(RefreshEventParticipations(participationPreview: const []));
    await bloc.firstWhenNotLoading;
    expect(bloc.state.totalCount, 16);
    bloc.add(PromoteEventParticipant(userId: 1));
    await bloc.stream.firstWhere(
      (s) => s is EventParticipationsOperationSuccess,
    );
    expect(bloc.state.status, EventParticipationsStatus.success);
    bloc.add(LoadEventParticipationsNextPage());
    await bloc.firstWhenNotLoading;
    expect(api.pages, [0, 1]);
    expect(bloc.state.hasMore, isFalse);
    bloc.add(RemoveEventParticipant(userId: 1));
    final deleted = await bloc.stream.firstWhere(
      (s) => s is EventParticipationsDeleted,
    );
    expect(deleted.status, EventParticipationsStatus.success);
    expect(deleted.totalCount, 15);
  });

  test('a removal before the last page updates the page boundary', () async {
    final api = _Api();
    final bloc = createBloc(api);
    addTearDown(bloc.close);
    bloc.add(RefreshEventParticipations(participationPreview: const []));
    await bloc.firstWhenNotLoading;
    bloc.add(RemoveEventParticipant(userId: 2));
    await bloc.firstWhenNotLoading;
    expect(api.pages, [0, 0]);
    expect(bloc.state.totalCount, 15);
    expect(bloc.state.hasMore, isFalse);
    expect(bloc.state.participants.last.user.username, 'Élodie Perrin');
  });

  testWidgets('registered members use the full count and search loaded pages', (
    tester,
  ) async {
    final api = _Api();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final base = EventDetails.empty();
    final details = base.copyWith(
      event: base.event.copyWith(id: 7, name: 'La table des huit · Démo'),
      previewParticipantsCount: 16,
      previewParticipants: api.members.take(4).toList(),
      callerParticipation: api.members[6].toEventCallerParticipation(),
    );
    Future<void> render(ThemeData theme) => tester.pumpWidget(
      BlocProvider<EventParticipationBloc>(
        create: (_) => createBloc(api),
        child: MaterialApp(
          theme: theme,
          home: RepaintBoundary(
            key: key,
            child: EventParticipationsScreen(
              eventDetails: details,
              participationPreview: details.previewParticipants,
            ),
          ),
        ),
      ),
    );
    await render(HollyTheme.dark);
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => precacheImage(DefaultProfilePicture.asset, key.currentContext!),
    );
    await tester.pumpAndSettle();
    expect(find.text('16 inscrits · 15 affichés'), findsOneWidget);
    expect(find.text('Camille Roche'), findsOneWidget);
    await capture(tester, key, 'inscrits');
    for (final mode in Brightness.values) {
      final theme = HollyTheme.club(
        mode,
        mode == Brightness.dark
            ? {'accent': '#D591FF', 'action': '#FF8EA3'}
            : {'accent': '#782C92', 'action': '#A03056'},
      );
      await render(theme);
      await tester.pumpAndSettle();
      final images = tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(DefaultProfilePicture),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect(images.length, greaterThan(1));
      for (final box in images) {
        expect(
          (box.decoration as BoxDecoration).image?.colorFilter,
          theme.colorScheme.illustrationFilter,
        );
      }
      await capture(tester, key, 'inscrits-club-${mode.name}');
    }
    await tester.enterText(find.byType(TextField), 'elodie');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('parmi les 15 premiers inscrits'),
      findsOneWidget,
    );
    await tester.tap(find.text('Chercher dans la suite'));
    await tester.pumpAndSettle();
    expect(api.pages, [0, 1]);
    expect(find.text('Élodie Perrin'), findsOneWidget);
    expect(find.text('Camille Roche'), findsNothing);
    await tester.tap(find.byTooltip('Effacer la recherche'));
    await tester.pumpAndSettle();
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, -1800),
      1200,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.text('Élodie Perrin')).dy,
      lessThan(tester.getTopLeft(find.text('Ajouter des membres')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('only available club members can be selected', (tester) async {
    final api = _Api();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 670);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => EventCandidatesBloc(
          eventId: 7,
          eventParticipationsRepository: EventParticipationRepository(
            eventParticipationsApi: api,
          ),
          eventRepository: _Events(),
        )..add(SubscribeToEventCandidates()),
        child: MaterialApp(
          theme: HollyTheme.light,
          home: RepaintBoundary(
            key: key,
            child: const EventCandidatesScreen(eventId: 7),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aïcha Diallo'));
    await tester.pumpAndSettle();
    expect(find.text('Ajouter (1)'), findsNothing);
    await tester.tap(find.text('Camille Roche'));
    await tester.pumpAndSettle();
    expect(find.text('Ajouter (1)'), findsOneWidget);
    await capture(tester, key, 'ajouter-inscrits');
    await tester.tap(find.byTooltip('Effacer la sélection'));
    await tester.pumpAndSettle();
    expect(find.text('Ajouter (1)'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
