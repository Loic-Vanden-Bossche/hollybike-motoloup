import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/group/group_board.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/event/group/ride_group_screen.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_state.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'ride_group_test.dart' show fixture;

class _People extends Cubit<UserPositionsState> {
  _People() : super(UserPositionsInitial());
}

class _Roster extends Fake implements RideGroupApi {
  int reads = 0;
  Future<RideGroup> Function() next = () async => fixture();

  @override
  Future<RideGroup> request([Map<String, dynamic>? change]) {
    reads++;
    return next();
  }

  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late _People people;
  late _Roster api;
  late int refreshes;

  setUp(() {
    people = _People();
    addTearDown(people.close);
    api = _Roster();
    refreshes = 0;
  });

  Future<void> open(WidgetTester t, {bool active = true}) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(
      MaterialApp(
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
            body: RideGroupScreen(
              self: 1,
              people: people,
              api: api,
              active: active,
              roster: const Text('Tous les participants'),
              onRefreshEvent: () async {
                refreshes++;
              },
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('roster remains available while loading and on network failure', (
    t,
  ) async {
    final pending = Completer<RideGroup>();
    api.next = () => pending.future;
    await open(t);
    expect(find.text('Tous les participants'), findsOneWidget);
    expect(find.text('Chargement du groupe…'), findsOneWidget);
    pending.completeError(TimeoutException('offline'));
    await t.pumpAndSettle();
    expect(find.text('Tous les participants'), findsOneWidget);
    api.next = () async => fixture(phase: 'Scheduled');
    await t.tap(find.text('Réessayer'));
    await t.pumpAndSettle();
    expect(find.byType(GroupBoard), findsOneWidget);
    expect(refreshes, 0);
    expect(api.reads, 2);
    await t.pump(const Duration(seconds: 15));
    expect(api.reads, 2);
    await t.pump(const Duration(seconds: 15));
    expect(api.reads, 3);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('tab, route and app visibility control a single roster poller', (
    t,
  ) async {
    await open(t, active: false);
    await t.pump(const Duration(minutes: 1));
    expect(api.reads, 0);
    await open(t);
    await t.pumpAndSettle();
    expect(api.reads, 1);
    final nav = Navigator.of(t.element(find.byType(GroupBoard)));
    unawaited(
      nav.push<void>(MaterialPageRoute(builder: (_) => const Scaffold())),
    );
    await t.pumpAndSettle();
    await t.pump(const Duration(minutes: 1));
    expect(api.reads, 1);
    nav.pop();
    await t.pumpAndSettle();
    expect(api.reads, 2);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump(const Duration(minutes: 1));
    expect(api.reads, 2);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(api.reads, 3);
    await t.pump(const Duration(seconds: 10));
    expect(api.reads, 4);
    await open(t, active: false);
    await t.pump(const Duration(minutes: 1));
    expect(api.reads, 4);
  });

  testWidgets(
    'lost access drops cached links and stale reads cannot restore them',
    (t) async {
      final pending = Completer<RideGroup>();
      api.next = () => pending.future;
      await open(t);
      await open(t, active: false);
      api.next = () async {
        final options = RequestOptions(path: '/group');
        throw DioException(
          requestOptions: options,
          response: Response(requestOptions: options, statusCode: 403),
        );
      };
      await open(t);
      pending.complete(fixture());
      await t.pumpAndSettle();
      expect(find.text('Tous les participants'), findsNothing);
      expect(find.byType(GroupBoard), findsNothing);
      await t.pump(const Duration(minutes: 1));
      expect(api.reads, 2);
      api.next = () async => fixture();
      await t.tap(find.text('Actualiser la sortie'));
      await t.pumpAndSettle();
      expect(refreshes, 1);
      expect(find.byType(GroupBoard), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('departure refreshes the ride details once', (t) async {
    api.next = () async => fixture(phase: 'Scheduled');
    await open(t);
    await t.pumpAndSettle();
    expect(refreshes, 0);
    api.next = () async => fixture();
    await t.pump(const Duration(seconds: 30));
    await t.pumpAndSettle();
    expect(refreshes, 1);
    await t.pump(const Duration(seconds: 10));
    expect(refreshes, 1);
    await t.pumpWidget(const SizedBox());
  });

  for (final phase in ['Finished', 'Cancelled']) {
    testWidgets('a live ride becoming $phase disables all edits', (t) async {
      await open(t);
      await t.pumpAndSettle();
      expect(find.byType(GroupBoard), findsOneWidget);
      api.next = () async => fixture(phase: phase);
      await t.pump(const Duration(seconds: 10));
      await t.pumpAndSettle();
      expect(find.byType(GroupBoard), findsNothing);
      expect(find.text('Tous les participants'), findsNothing);
      expect(find.text('Actualiser la sortie'), findsOneWidget);
      expect(refreshes, 1);
      await t.pump(const Duration(minutes: 1));
      expect(refreshes, 1);
      expect(api.reads, 2);
    });
  }

  testWidgets('the signal sheet does not reselect an expired status', (
    t,
  ) async {
    api.next = () async => RideGroup.fromJson({
      'self': 1,
      'phase': 'Now',
      'now': 1000000,
      'start': 0,
      'members': [
        {
          'id': 1,
          'name': 'Inès',
          'organizer': false,
          'pace': 'main',
          'duty': 'rider',
          'attendance': 'here',
          'signal': 'fuel',
          'reported': 90000,
        },
      ],
    });
    await open(t);
    await t.pumpAndSettle();
    await t.tap(find.text('Envoyer un statut'));
    await t.pumpAndSettle();
    expect(t.widget<SignalSheet>(find.byType(SignalSheet)).current, isNull);
    await t.pumpWidget(const SizedBox());
  });
}
