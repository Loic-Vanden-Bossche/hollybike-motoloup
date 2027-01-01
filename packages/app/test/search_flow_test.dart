import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/search/bloc/search_bloc.dart';
import 'package:hollybike/search/bloc/search_event.dart';
import 'package:hollybike/search/bloc/search_state.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/user/types/minimal_user.dart';

class _Events extends Fake implements EventApi {
  final slow = Completer<void>();
  final calls = <(String?, int)>[];
  final failures = <int>{};
  @override
  Future<PaginatedList<MinimalEvent>> getEvents(
    String? requestType,
    int page,
    int eventsPerPage, {
    int? userId,
    int? sectionId,
    String? query,
  }) async {
    calls.add((query, page));
    if (failures.contains(page)) throw Exception('offline');
    if (query == 'lent') await slow.future;
    if (query == 'panne') throw Exception('offline');
    final date = DateTime.utc(2026, 12, 17);
    return PaginatedList(
      page: page,
      perPage: eventsPerPage,
      totalPages: query == 'Alpes' ? 1 : 2,
      totalItems: query == 'Alpes' ? 1 : eventsPerPage + 1,
      items: [
        MinimalEvent(
          id: page + 1,
          name: query!,
          owner: MinimalUser.empty(),
          status: EventStatusState.scheduled,
          startDate: date,
          createdAt: date,
          updatedAt: date,
        ),
      ],
    );
  }
}

class _Profiles extends Fake implements ProfileRepository {
  final calls = <(String, int?, int)>[];
  final failures = <int>{};
  @override
  Future<PaginatedList<MinimalUser>> searchProfiles(
    int? page,
    int size,
    String query,
  ) async {
    calls.add((query, page, size));
    if (failures.contains(page ?? 0)) throw Exception('offline');
    if (query == 'panne profils') throw Exception('offline');
    return PaginatedList(
      page: page ?? 0,
      perPage: size,
      totalPages: 2,
      totalItems: size + 1,
      items: [MinimalUser.empty().copyWith(username: query, id: page ?? 0)],
    );
  }
}

void main() {
  late _Events events;
  late _Profiles profiles;
  late SearchBloc bloc;
  setUp(() {
    events = _Events();
    profiles = _Profiles();
    bloc = SearchBloc(
      eventRepository: EventRepository(eventApi: events),
      profileRepository: profiles,
    )..add(SubscribeToEventsSearch());
  });
  tearDown(() => bloc.close());

  test('Les profils démarrent en parallèle et une réponse tardive ne remplace pas la recherche', () async {
    bloc.add(RefreshSearch(query: 'lent'));
    await pumpEventQueue();
    expect(profiles.calls.single.$1, 'lent');
    bloc.add(RefreshSearch(query: 'Annecy'));
    await pumpEventQueue();
    expect(bloc.state.status, SearchStatus.success);
    events.slow.complete();
    await pumpEventQueue();
    expect(bloc.state.events.single.name, 'Annecy');
    expect(bloc.state.profiles.single.username, 'Annecy');
    expect(bloc.state.lastSearchQuery, 'Annecy');
  });

  test('Une recherche effacée ne revient pas après la réponse', () async {
    bloc.add(RefreshSearch(query: 'lent'));
    await pumpEventQueue();
    bloc.add(ResetSearch());
    await pumpEventQueue();
    events.slow.complete();
    await pumpEventQueue();
    expect(bloc.state.status, SearchStatus.initial);
    expect(bloc.state.events, isEmpty);
  });

  test(
    'La pagination des profils garde sa taille et s’arrête à la dernière page',
    () async {
      bloc.add(RefreshSearch(query: 'Alpes'));
      await pumpEventQueue();
      bloc.add(LoadProfilesSearchNextPage());
      await pumpEventQueue();
      expect(profiles.calls.last, ('Alpes', 1, profiles.calls.first.$3));
      expect(bloc.state.hasMoreProfiles, isFalse);
      expect(bloc.state.profiles, hasLength(2));
      expect(bloc.state.hasMoreEvents, isFalse);
    },
  );

  test(
    'Une panne garde les résultats de l’autre service et permet de relancer',
    () async {
      bloc.add(RefreshSearch(query: 'panne'));
      await pumpEventQueue();
      expect(bloc.state.status, SearchStatus.error);
      expect(bloc.state.lastSearchQuery, 'panne');
      expect(bloc.state.profiles.single.username, 'panne');
      expect(bloc.state.hasMoreEvents, isFalse);
      bloc.add(RefreshSearch(query: 'panne profils'));
      await pumpEventQueue();
      expect(bloc.state.status, SearchStatus.error);
      expect(bloc.state.events.single.name, 'panne profils');
      expect(bloc.state.hasMoreProfiles, isFalse);
      bloc.add(RefreshSearch(query: 'Bauges'));
      await pumpEventQueue();
      expect(bloc.state.status, SearchStatus.success);
    },
  );

  test(
    'Une seconde page de profils ne masque pas la panne des sorties',
    () async {
      events.failures.add(0);
      bloc.add(RefreshSearch(query: 'Lac'));
      await pumpEventQueue();
      bloc.add(LoadProfilesSearchNextPage());
      await pumpEventQueue();
      expect(bloc.state.profiles, hasLength(2));
      expect(bloc.state.status, SearchStatus.error);
      expect(bloc.state.eventsNextPage, 0);
      events.failures.clear();
      bloc.add(LoadEventsSearchNextPage(retry: true));
      await pumpEventQueue();
      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.events.single.name, 'Lac');
      expect(bloc.state.profiles, hasLength(2));
      expect(profiles.calls, hasLength(2));
    },
  );

  test(
    'Une seconde page de sorties ne masque pas la panne des profils',
    () async {
      profiles.failures.add(0);
      bloc.add(RefreshSearch(query: 'Lac'));
      await pumpEventQueue();
      bloc.add(LoadEventsSearchNextPage());
      await pumpEventQueue();
      expect(bloc.state.events, hasLength(2));
      expect(bloc.state.status, SearchStatus.error);
      expect(bloc.state.profilesNextPage, 0);
      profiles.failures.clear();
      bloc.add(LoadProfilesSearchNextPage(retry: true));
      await pumpEventQueue();
      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.profiles.single.username, 'Lac');
      expect(profiles.calls.last.$2, isNull);
      expect(bloc.state.events, hasLength(2));
      expect(events.calls, hasLength(2));
    },
  );

  test('Une panne de chaque côté attend un nouvel essai explicite sur la même page', () async {
    profiles.failures.add(1);
    events.failures.add(1);
    bloc.add(RefreshSearch(query: 'Lac'));
    await pumpEventQueue();
    for (var i = 0; i < 2; i++) {
      bloc.add(LoadEventsSearchNextPage());
      bloc.add(LoadProfilesSearchNextPage());
      await pumpEventQueue();
    }
    expect(events.calls, [('Lac', 0), ('Lac', 1)]);
    expect(profiles.calls.map((c) => c.$2), [null, 1]);
    expect(bloc.state.eventsProgress, SearchProgress.failed);
    expect(bloc.state.profilesProgress, SearchProgress.failed);
    events.failures.clear();
    bloc.add(LoadEventsSearchNextPage(retry: true));
    bloc.add(LoadEventsSearchNextPage(retry: true));
    await pumpEventQueue();
    expect(bloc.state.status, SearchStatus.error);
    expect(bloc.state.events.map((e) => e.id), [1, 2]);
    expect(bloc.state.profiles, hasLength(1));
    expect(events.calls, [('Lac', 0), ('Lac', 1), ('Lac', 1)]);
    profiles.failures.clear();
    bloc.add(LoadProfilesSearchNextPage(retry: true));
    await pumpEventQueue();
    expect(bloc.state.status, SearchStatus.success);
    expect(bloc.state.profiles.map((e) => e.id), [0, 1]);
    expect(profiles.calls.map((c) => c.$2), [null, 1, 1]);
  });
}
