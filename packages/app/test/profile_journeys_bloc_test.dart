import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_bloc.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_event.dart';
import 'package:hollybike/profile/bloc/profile_journeys_bloc/profile_journeys_state.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/type/journey_order.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

typedef _Page = PaginatedList<UserJourney>;

_Page _page(List<int> ids, {int index = 0, int? total, int pages = 1}) =>
    PaginatedList(
      page: index,
      perPage: 10,
      totalPages: pages,
      totalItems: total ?? ids.length,
      items: [
        for (final id in ids)
          UserJourney.fromJson({
            'id': id,
            'file': 'trace',
            'created_at': '2026-12-18T17:28:00Z',
          }),
      ],
    );

typedef _Request = ({
  int page,
  int user,
  String query,
  JourneyOrder order,
  Completer<_Page> result,
});

class _History extends Fake implements UserJourneyRepository {
  final requests = <_Request>[];

  @override
  Future<_Page> refreshUserJourneys(
    int size,
    int userId, {
    String query = '',
    JourneyOrder order = JourneyOrder.newest,
  }) => fetchUserJourneys(0, size, userId, query: query, order: order);

  @override
  Future<_Page> fetchUserJourneys(
    int page,
    int size,
    int userId, {
    String query = '',
    JourneyOrder order = JourneyOrder.newest,
  }) {
    final result = Completer<_Page>();
    requests.add((
      page: page,
      user: userId,
      query: query,
      order: order,
      result: result,
    ));
    return result.future;
  }
}

void main() {
  late _History history;
  late ProfileJourneysBloc bloc;

  setUp(() {
    history = _History();
    bloc = ProfileJourneysBloc(userJourneyRepository: history, userId: 7);
    addTearDown(bloc.close);
  });

  Future<Completer<_Page>> start(ProfileJourneysEvent event) async {
    final loading = bloc.stream.first;
    bloc.add(event);
    expect((await loading).status, ProfileJourneysStatus.loading);
    return history.requests.last.result;
  }

  Future<void> refresh(_Page page) async {
    final request = await start(RefreshProfileJourneys());
    request.complete(page);
    await bloc.firstWhenNotLoading;
  }

  Iterable<int> ids() => bloc.state.userJourneys.map((ride) => ride.id);

  test('a full final page never schedules an empty extra request', () async {
    expect(bloc.state.totalItems, isNull);
    await refresh(_page(List.generate(10, (id) => id)));
    expect(bloc.state.totalItems, 10);
    expect(bloc.state.hasMore, isFalse);
    bloc.add(LoadProfileJourneysNextPage());
    await Future<void>.delayed(Duration.zero);
    expect(history.requests.single.user, 7);
  });

  test(
    'short and overlapping pages respect server totals, order and IDs',
    () async {
      await refresh(_page([4, 3], total: 4, pages: 2));
      expect(bloc.state.hasMore, isTrue);
      final next = await start(LoadProfileJourneysNextPage());
      bloc.add(LoadProfileJourneysNextPage());
      await Future<void>.delayed(Duration.zero);
      expect(history.requests.map((r) => r.page), [0, 1]);
      next.complete(_page([3, 2, 1, 1], index: 1, total: 4, pages: 2));
      await bloc.firstWhenNotLoading;
      expect(ids(), [4, 3, 2, 1]);
      expect(bloc.state.hasMore, isFalse);
    },
  );

  test('transient errors preserve rides and retry the failed page', () async {
    await refresh(_page([4], total: 2, pages: 2));
    final next = await start(LoadProfileJourneysNextPage());
    next.completeError(TimeoutException('offline'));
    await bloc.firstWhenNotLoading;
    expect(ids(), [4]);
    expect(bloc.state.status, ProfileJourneysStatus.error);
    expect(bloc.state.refreshFailed, isFalse);
    expect(bloc.state.nextPage, 1);
    expect(bloc.state.hasMore, isTrue);
    final retry = await start(LoadProfileJourneysNextPage());
    retry.complete(_page([3], index: 1, pages: 2, total: 2));
    await bloc.firstWhenNotLoading;
    final reload = await start(RefreshProfileJourneys());
    reload.completeError(TimeoutException('offline'));
    await bloc.firstWhenNotLoading;
    expect(ids(), [4, 3]);
    expect(bloc.state.totalItems, 2);
    expect(bloc.state.refreshFailed, isTrue);
    await refresh(_page([], pages: 0));
    expect(history.requests.map((r) => r.page), [0, 1, 1, 0, 0]);
    expect(bloc.state.refreshFailed, isFalse);
    expect(bloc.state.totalItems, 0);
    expect(ids(), isEmpty);
  });

  test(
    'late append and refresh responses cannot replace newer rides',
    () async {
      await refresh(_page([4], total: 2, pages: 2));
      final next = await start(LoadProfileJourneysNextPage());
      final old = await start(RefreshProfileJourneys());
      await refresh(_page([7]));
      next.complete(_page([3], index: 1, total: 2, pages: 2));
      old.completeError(TimeoutException('offline'));
      await Future<void>.delayed(Duration.zero);
      expect(ids(), [7]);
      expect(bloc.state.status, ProfileJourneysStatus.success);
      expect(bloc.state.totalItems, 1);
      expect(bloc.state.nextPage, 1);
    },
  );

  test(
    'latest query wins and keeps its order across pages and refreshes',
    () async {
      await refresh(_page([4], total: 2, pages: 2));
      final old = await start(
        ChangeProfileJourneyView(query: 'col', order: JourneyOrder.newest),
      );
      expect(ids(), isEmpty);
      expect(bloc.state.totalItems, isNull);
      final current = await start(
        ChangeProfileJourneyView(query: ' lac ', order: JourneyOrder.distance),
      );
      current.complete(_page([5], total: 2, pages: 2));
      await bloc.firstWhenNotLoading;
      old.complete(_page([9]));
      await Future<void>.delayed(Duration.zero);
      expect(ids(), [5]);
      expect(bloc.state.query, 'lac');
      expect(bloc.state.order, JourneyOrder.distance);
      final next = await start(LoadProfileJourneysNextPage());
      next.complete(_page([6], index: 1, total: 2, pages: 2));
      await bloc.firstWhenNotLoading;
      expect(ids(), [5, 6]);
      await refresh(_page([5]));
      expect(history.requests.skip(2).map((r) => (r.page, r.query, r.order)), [
        (0, 'lac', JourneyOrder.distance),
        (1, 'lac', JourneyOrder.distance),
        (0, 'lac', JourneyOrder.distance),
      ]);
      final sorted = await start(
        ChangeProfileJourneyView(query: 'lac', order: JourneyOrder.climb),
      );
      expect(ids(), isEmpty);
      sorted.completeError(TimeoutException('offline'));
      await bloc.firstWhenNotLoading;
      expect(bloc.state.refreshFailed, isTrue);
      await refresh(_page([6]));
      expect(history.requests.last.order, JourneyOrder.climb);
      expect(ids(), [6]);
    },
  );

  test('loss of access clears private journeys and totals', () async {
    await refresh(_page([4], total: 2, pages: 2));
    final next = await start(LoadProfileJourneysNextPage());
    final request = RequestOptions(path: '/user-journeys/user/7');
    next.completeError(
      DioException(
        requestOptions: request,
        response: Response(statusCode: 403, requestOptions: request),
      ),
    );
    await bloc.firstWhenNotLoading;
    expect(ids(), isEmpty);
    expect(bloc.state.totalItems, isNull);
    expect(bloc.state.refreshFailed, isTrue);
    expect(bloc.state.hasMore, isFalse);
  });
}
