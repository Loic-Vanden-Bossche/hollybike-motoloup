import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/group/group_directory.dart';
import 'package:hollybike/event/services/participation/event_participation_api.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/participation/event_caller_participation_step_journey.dart';
import 'package:hollybike/event/types/participation/event_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

EventParticipation _member(int id, {String? name}) => EventParticipation(
  user: MinimalUser.empty().copyWith(id: id, username: name ?? 'Pilote $id'),
  isImagesPublic: false,
  role: id == 1 ? EventRole.organizer : EventRole.member,
  joinedDateTime: DateTime.utc(2026, 12, 12),
  journey: null,
);

EventDetails _details(List<EventParticipation> members, {int? total}) {
  final details = EventDetails.empty();
  return details.copyWith(
    event: details.event.copyWith(id: 7, status: EventStatusState.finished),
    previewParticipants: members,
    previewParticipantsCount: total ?? members.length,
  );
}

class _Api extends Fake implements EventParticipationsApi {
  final requests = <(int, int)>[];
  final responses = <Completer<PaginatedList<EventParticipation>>>[];

  @override
  Future<PaginatedList<EventParticipation>> getParticipations(
    int eventId,
    int page,
    int eventsPerPage,
  ) {
    requests.add((eventId, page));
    final answer = Completer<PaginatedList<EventParticipation>>();
    responses.add(answer);
    return answer.future;
  }

  void resolve(List<EventParticipation> members, {int? total, int pages = 1}) {
    responses.last.complete(
      PaginatedList(
        page: requests.last.$2,
        perPage: 15,
        totalItems: total ?? members.length,
        totalPages: pages,
        items: members,
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late _Api api;
  late EventParticipationRepository repository;
  late int opens;
  EventParticipation? selected;

  setUp(() {
    api = _Api();
    repository = EventParticipationRepository(eventParticipationsApi: api);
    opens = 0;
    selected = null;
  });

  Future<void> show(
    WidgetTester t,
    EventDetails details, {
    bool large = false,
  }) async {
    await t.pumpWidget(
      RepositoryProvider.value(
        value: repository,
        child: MaterialApp(
          theme: large ? HollyTheme.dark : HollyTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: GroupDirectory(
                details: details,
                onAll: () => opens++,
                onMember: (person) => selected = person,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'a complete preview opens the right participant and marks only existing rides',
    (t) async {
      final journey = UserJourney.fromJson({
        'id': 42,
        'file': 'trace',
        'created_at': '2026-12-20T09:30:00Z',
      });
      final host = _member(1).copyWith(journey: journey);
      final friend = _member(2).copyWith(
        stepJourneys: [
          EventCallerParticipationStepJourney(
            stepId: 3,
            journey: journey,
            hasRecordedPositions: false,
          ),
        ],
      );
      final data = _details([host, friend, _member(3)])
          .copyWith(callerParticipation: host.toEventCallerParticipation());
      await show(t, data);
      expect(find.text('Vous'), findsOneWidget);
      expect(find.text('Organisateur de la sortie'), findsOneWidget);
      expect(find.byIcon(Icons.route_rounded), findsNWidgets(2));
      expect(find.text('Afficher la suite'), findsNothing);
      await t.tap(find.text('Pilote 2'));
      expect(selected, same(friend));
      await t.tap(find.text('Voir tout'));
      expect(opens, 1);
      await show(
        t,
        data.copyWith(
          event: data.event.copyWith(status: EventStatusState.canceled),
          callerParticipation: null,
        ),
      );
      expect(find.text('Vous'), findsNothing);
      expect(find.byIcon(Icons.route_rounded), findsNothing);
      expect(api.requests, isEmpty);
    },
  );

  testWidgets(
    'twelve participants expand in place and search matches accents',
    (t) async {
      final members = [
        for (int id = 1; id <= 11; id++) _member(id),
        _member(12, name: 'Léna Dupré'),
      ];
      await show(t, _details(members.take(5).toList(), total: 12));
      expect(api.requests, isEmpty);
      expect(find.byType(TextField), findsNothing);
      await t.tap(find.text('Afficher la suite'));
      await t.pump();
      expect(api.requests, [(7, 0)]);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      api.resolve(members);
      await t.pumpAndSettle();
      expect(find.text('Léna Dupré'), findsOneWidget);
      expect(find.text('Afficher la suite'), findsNothing);
      await t.enterText(find.byType(TextField), 'LENA dup');
      await t.pump();
      expect(find.text('Pilote 1'), findsNothing);
      await t.tap(find.text('Léna Dupré'));
      expect(selected, same(members.last));
      await t.enterText(find.byType(TextField), 'aucune');
      await t.pump();
      expect(find.text('Aucun résultat pour ce nom.'), findsOneWidget);
      await t.tap(find.byTooltip('Effacer la recherche'));
      await t.pump();
      expect(find.text('Pilote 1'), findsOneWidget);
      expect(api.requests, [(7, 0)]);
    },
  );

  testWidgets(
    'pagination replaces stale entries, deduplicates and retries the failed page',
    (t) async {
      await show(t, _details([_member(7)], total: 3));
      await t.tap(find.text('Afficher la suite'));
      api.resolve([_member(1), _member(2)], total: 3, pages: 2);
      await t.pumpAndSettle();
      expect(find.text('Pilote 7'), findsNothing);
      await t.tap(find.text('Afficher la suite'));
      api.responses.last.completeError(StateError('offline'));
      await t.pumpAndSettle();
      expect(find.text('Pilote 2'), findsOneWidget);
      await t.tap(find.text('Réessayer'));
      api.resolve([_member(2), _member(3)], total: 3, pages: 2);
      await t.pumpAndSettle();
      expect(api.requests, [(7, 0), (7, 1), (7, 1)]);
      expect(find.text('Pilote 2'), findsOneWidget);
      expect(find.text('Pilote 3'), findsOneWidget);
      expect(find.text('Afficher la suite'), findsNothing);
    },
  );

  testWidgets('lost access hides previously loaded participants', (t) async {
    await show(t, _details([_member(1)], total: 3));
    await t.tap(find.text('Afficher la suite'));
    final options = RequestOptions(path: '/events/7/participations');
    api.responses.last.completeError(
      DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 403),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Pilote 1'), findsNothing);
    expect(find.text('Voir tout'), findsNothing);
    expect(find.textContaining('Liste inaccessible'), findsOneWidget);
    await show(t, _details([_member(2)]));
    expect(find.text('Pilote 2'), findsOneWidget);
  });

  testWidgets(
    'new details isolate in-flight responses even for the same event',
    (t) async {
      await show(t, _details([], total: 1));
      await t.tap(find.text('Afficher la liste'));
      await t.pump();
      await show(t, _details([]));
      api.resolve([_member(2)]);
      await t.pumpAndSettle();
      expect(find.text('Aucun participant inscrit.'), findsOneWidget);
      expect(find.text('Pilote 2'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets('a large local list stays readable at 320px with doubled text', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 844);
    addTearDown(t.view.reset);
    await show(
      t,
      _details([
        _member(1, name: 'Alexandre Dupré de la Roche-sur-Foron'),
        for (int i = 2; i <= 12; i++) _member(i),
      ]),
      large: true,
    );
    await t.ensureVisible(find.text('Afficher la suite'));
    await t.tap(find.text('Afficher la suite'));
    await t.pumpAndSettle();
    expect(find.text('Pilote 12'), findsOneWidget);
    expect(api.requests, isEmpty);
    expect(t.takeException(), isNull);
  });
}
