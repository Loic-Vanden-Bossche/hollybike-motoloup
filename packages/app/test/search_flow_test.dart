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
  @override
  Future<PaginatedList<MinimalEvent>> getEvents(
    String? requestType,
    int page,
    int eventsPerPage, {
    int? userId,
    int? sectionId,
    String? query,
  }) async {
    if (query == 'lent') await slow.future;
    if (query == 'panne') throw Exception('offline');
    final date = DateTime.utc(2026, 12, 17);
    return PaginatedList(
      page: page,
      perPage: eventsPerPage,
      totalPages: 1,
      totalItems: 1,
      items: [
        MinimalEvent(
          id: 1,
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
  @override
  Future<PaginatedList<MinimalUser>> searchProfiles(
    int? page,
    int size,
    String query,
  ) async {
    calls.add((query, page, size));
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
}
