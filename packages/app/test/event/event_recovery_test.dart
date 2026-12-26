import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/screens/event_details_screen.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/offline_page.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart' show ListenableProvider;
import 'package:shared_preferences/shared_preferences.dart';

import '../waitlist_test.dart' show fixture, ticket;
import 'poll_fixture.dart';
import 'visual_helpers.dart';

class _Api extends Fake implements EventApi {
  final details = EventDetails.empty().copyWith(
    event: Event.empty().copyWith(
      id: 18,
      name: 'Les cols du Dauphiné',
      startDate: DateTime(2030, 3, 10),
    ),
  );
  int reads = 0;
  bool offline = false;
  @override
  Future<EventDetails> getEventDetails(int eventId) async {
    expect(eventId, details.event.id);
    reads++;
    if (offline) throw StateError('offline');
    return details;
  }
}

class _Participations extends Fake implements EventParticipationRepository {}

class _Account extends Fake implements AuthBloc {
  _Account(PollAccount account)
    : state = AuthConnected(authSession: account.user!);
  @override
  final AuthState state;
  @override
  Stream<AuthState> get stream => const Stream.empty();
}

class _Library extends OfflineLibrary {
  _Library(PollAccount account)
    : super(
        api: (_, [payload]) => throw UnimplementedError(),
        directory: () => throw UnimplementedError(),
        live: () async => false,
        session: account.user!.key,
      );

  void restorePack(Pack pack) {
    packs[pack.id] = pack;
    notifyListeners();
  }
}

Pack _pack({int id = 18, String? day}) => Pack(Directory('fixture'), {
  'event': id,
  'day': day,
  'owner': 7,
  'name': 'Ma copie',
  'date': DateTime(2030, 3, 10).millisecondsSinceEpoch,
  'saved': DateTime(2030, 3, 9).millisecondsSinceEpoch,
  'steps': [],
  'people': [],
  'stations': [],
  'bytes': 1024,
  'map': {'vector': 0},
  'group': true,
  'fuel': false,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  for (final notification in [false, true]) {
    testWidgets(
      'Réessayer conserve la destination · notification $notification',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final account = PollAccount();
        final client = DioClient(authPersistence: account);
        addTearDown(client.dio.close);
        final library = _Library(account);
        addTearDown(library.dispose);
        final api = _Api();
        final repository = EventRepository(eventApi: api);
        if (notification) {
          // A previous instance of the same event remains open in the stack.
          final old = repository.eventDetailsStream(18).listen((_) {});
          addTearDown(old.cancel);
          await repository.fetchEventDetails(18);
          const day = '2030-03-10';
          library.dayPacks[(18, day)] = _pack(day: day);
        } else {
          library.packs[19] = _pack(id: 19);
        }
        api.offline = true;
        final before = api.reads;
        final requests = <String>[];
        client.dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              requests.add('${request.method} ${request.path}');
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 200,
                  data: {...fixture(), 'mine': ticket(held: true)},
                ),
              );
            },
          ),
        );
        final page = EventDetailsScreen(
          event: notification ? null : api.details.event.toMinimalEvent(),
          notificationEventId: notification ? 18 : null,
          animate: false,
          landing: notification
              ? EventLanding.registration
              : EventLanding.group,
        );
        final key = GlobalKey();
        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider<AuthBloc>.value(value: _Account(account)),
              RepositoryProvider.value(value: client),
              RepositoryProvider.value(value: repository),
              RepositoryProvider<EventParticipationRepository>.value(
                value: _Participations(),
              ),
              ListenableProvider<OfflineLibrary?>.value(value: library),
            ],
            child: MaterialApp(
              theme: notification ? HollyTheme.dark : HollyTheme.light,
              builder: (_, child) => RepaintBoundary(key: key, child: child),
              home: Builder(builder: page.wrappedRoute),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(api.reads, before + 1);
        expect(find.text('Sortie indisponible'), findsOneWidget);
        expect(requests, isEmpty);
        final copy = find.text('Ouvrir la copie téléchargée');
        if (!notification) {
          expect(copy, findsNothing);
          library.restorePack(_pack());
          await tester.pumpAndSettle();
        }
        expect(copy, findsOneWidget);
        await capture(
          tester,
          key,
          notification ? 'recovery-day' : 'recovery-event',
        );
        await tester.ensureVisible(copy);
        await tester.pumpAndSettle();
        await tester.tap(copy);
        await tester.pumpAndSettle();
        final saved = tester.widget<OfflinePage>(find.byType(OfflinePage));
        expect(saved.event, 18);
        expect(saved.day, notification ? '2030-03-10' : null);
        await tester.pageBack();
        await tester.pumpAndSettle();
        api.offline = false;
        await tester.ensureVisible(find.text('Réessayer'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Réessayer'));
        await tester.pumpAndSettle();
        expect(api.reads, before + 2);
        if (notification) {
          expect(requests, ['GET /events/18/waitlist']);
          expect(find.text('Mon inscription'), findsOneWidget);
          expect(find.textContaining('Confirmez avant le'), findsOneWidget);
          expect(find.text('Confirmer ma place'), findsOneWidget);
          expect(find.text('Décliner'), findsOneWidget);
          await capture(tester, key, 'offer-recovered');
          await tester.tap(find.byTooltip('Fermer'));
          await tester.pumpAndSettle();
          await repository.fetchEventDetails(18);
          await tester.pumpAndSettle();
          expect(find.text('Mon inscription'), findsNothing);
          expect(requests, hasLength(1));
        }
        expect(
          tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index,
          EventDetailsTab.group.index,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
