import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/add_event_button.dart';
import 'package:hollybike/event/widgets/event_form/event_date_input.dart';
import 'package:hollybike/event/widgets/event_form/event_time_input.dart';
import 'package:hollybike/event/polls/poll_forms.dart';
import 'package:hollybike/event/widgets/details/status/confirm_publication.dart';
import 'package:hollybike/shared/utils/dates.dart';
import 'package:hollybike/journey/service/journey_repository.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../waitlist_test.dart' show fixture;
import 'poll_fixture.dart';

class _Auth extends Fake implements AuthBloc {
  _Auth(PollAccount account)
    : state = AuthConnected(authSession: account.user!);
  @override
  final AuthState state;
  @override
  Stream<AuthState> get stream => const Stream.empty();
}

class _Journeys extends Fake implements JourneyRepository {}

class _Details extends Fake implements EventDetailsBloc {
  final _stream = StreamController<EventDetailsState>.broadcast();
  int published = 0;
  _Details({bool organizer = true, bool past = false}) {
    final initial = EventDetails.empty();
    state = EventDetailsState(
      eventDetails: initial.copyWith(
        event: initial.event.copyWith(
          id: 21,
          name: 'Entre les lacs',
          startDate: DateTime.now().add(Duration(days: past ? -5 : 10)),
          status: EventStatusState.pending,
        ),
        callerParticipation: EventCallerParticipation(
          userId: 7,
          role: organizer ? EventRole.organizer : EventRole.member,
          joinedDateTime: DateTime.now(),
          journey: null,
          hasRecordedPositions: false,
        ),
      ),
    );
  }
  @override
  late EventDetailsState state;
  @override
  Stream<EventDetailsState> get stream => _stream.stream;
  @override
  bool get isClosed => _stream.isClosed;
  @override
  Future<void> close() => _stream.close();

  void update(EventDetails next) {
    state = EventOperationSuccess(
      EventDetailsState(eventDetails: next),
      successMessage: 'OK',
    );
    _stream.add(state);
  }

  @override
  void add(EventDetailsEvent event) {
    if (event is PublishEvent) published++;
    if (event is EditEvent) {
      final current = state.eventDetails!;
      update(
        current.copyWith(
          event: current.event.copyWith(
            name: event.formData.name,
            description: event.formData.description,
          ),
        ),
      );
    }
  }
}

class _Repository extends Fake implements EventRepository {
  _Repository(this.bloc);
  final _Details bloc;
  @override
  Future<void> editBudget(int eventId, int? budget) async {
    final details = bloc.state.eventDetails!;
    expect(eventId, details.event.id);
    bloc.update(
      details.copyWith(event: details.event.copyWith(budget: budget)),
    );
  }
}

Future<void> _open(WidgetTester tester, _Details bloc) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(bloc.close);
  final account = PollAccount();
  final client = DioClient(authPersistence: account);
  addTearDown(client.dio.close);
  final seats = fixture()..['manager'] = true;
  client.dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (request, handler) {
        expect(request.path, '/events/21/waitlist');
        if (request.method == 'POST') {
          expect(request.data['action'], 'limits');
          seats.addAll(request.data);
        }
        handler.resolve(
          Response(requestOptions: request, statusCode: 200, data: seats),
        );
      },
    ),
  );
  final router = RootStackRouter.build(
    routes: [
      NamedRouteDef(
        name: 'Agenda',
        path: '/',
        builder: (context, _) => Scaffold(
          body: Column(
            children: [
              const AddEventButton(),
              TextButton(
                onPressed: () => confirmPublication(context),
                child: const Text('Récapitulatif'),
              ),
            ],
          ),
        ),
      ),
    ],
  );
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<DioClient>.value(value: client),
        RepositoryProvider<EventRepository>.value(value: _Repository(bloc)),
        RepositoryProvider<JourneyRepository>.value(value: _Journeys()),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: _Auth(account)),
          BlocProvider<EventDetailsBloc>.value(value: bloc),
        ],
        child: MaterialApp.router(
          theme: HollyTheme.dark,
          routerConfig: router.config(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  for (final (hour, minute) in [(15, 0), (23, 30)]) {
    testWidgets('Fin masquée et créneau du sondage · $hour h $minute', (
      t,
    ) async {
      await _open(t, _Details());
      await _tap(t, 'Créer');
      final start = DateTime(2032, 6, 12, hour, minute);
      final finish = start.add(const Duration(hours: 1));
      t
          .widget<EventDateInput>(find.byType(EventDateInput))
          .onDateChanged(DateUtils.dateOnly(start));
      await t.pumpAndSettle();
      t
          .widget<EventTimeInput>(find.byType(EventTimeInput))
          .onTimeChanged(TimeOfDay.fromDateTime(start));
      await t.pumpAndSettle();
      final automatic = start.add(const Duration(hours: 4));
      expect(
        find.text(
          'Fin prévue ${formatReadableDate(automatic)} · 4 h par défaut',
        ),
        findsOneWidget,
      );
      await _tap(t, 'Définir une durée');
      expect(find.textContaining('4 h par défaut'), findsNothing);
      final end = t.widget<EventTimeInput>(find.byType(EventTimeInput).last);
      expect(DateUtils.isSameDay(end.date, finish), isTrue);
      expect(end.time, TimeOfDay.fromDateTime(finish));
      await _tap(t, 'Sonder le club');
      final slot = t.widget<PollEditor>(find.byType(PollEditor)).initialSlot!;
      expect(slot.start, start);
      expect(slot.finish, finish);
      expect(find.byTooltip('Retirer'), findsOneWidget);
      final edit = find.byIcon(Icons.edit_outlined);
      await t.ensureVisible(edit);
      await t.pumpAndSettle();
      await t.tap(edit);
      await t.pumpAndSettle();
      expect(find.text('Modifier la date'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Enregistrer le brouillon'), findsOneWidget);
    });
  }

  testWidgets(
    'Un départ passé est expliqué au lieu de créer une proposition périmée',
    (t) async {
      await _open(t, _Details());
      await _tap(t, 'Créer');
      t
          .widget<EventDateInput>(find.byType(EventDateInput))
          .onDateChanged(DateTime(2020));
      await t.pumpAndSettle();
      await _tap(t, 'Sonder le club');
      expect(
        find.textContaining('Le départ saisi est déjà passé'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Sonder le club reprend la saisie et le retour conserve le formulaire',
    (tester) async {
      await _open(tester, _Details());
      await _tap(tester, 'Créer');
      expect(find.text('Enregistrer le brouillon'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Col du Chat');
      await tester.enterText(
        find.byType(TextFormField).last,
        'Parking de la mairie',
      );
      await _tap(tester, 'Sonder le club');
      expect(find.text('Nouveau sondage'), findsOneWidget);
      expect(find.text('Col du Chat'), findsOneWidget);
      expect(find.text('Parking de la mairie'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Enregistrer le brouillon'), findsOneWidget);
      expect(find.text('Col du Chat'), findsOneWidget);
    },
  );

  testWidgets(
    'Les places, le budget et le rendez-vous restent modifiables avant publication',
    (tester) async {
      final bloc = _Details();
      await _open(tester, bloc);
      await _tap(tester, 'Récapitulatif');
      expect(find.text('16 personnes · 12 motos'), findsOneWidget);
      await _tap(tester, 'Places');
      await tester.enterText(find.byType(TextField).first, '18');
      await _tap(tester, 'Enregistrer les limites');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('18 personnes · 12 motos'), findsOneWidget);
      await _tap(tester, 'Rendez-vous');
      await tester.enterText(find.byType(TextFormField).last, 'Parking du lac');
      await _tap(tester, 'Sauvegarder');
      expect(find.textContaining('Parking du lac'), findsOneWidget);
      await _tap(tester, 'Budget');
      await tester.enterText(find.byType(TextFormField), '45.50');
      await _tap(tester, 'Ajouter');
      expect(bloc.state.eventDetails!.event.budget, 4550);
      await _tap(tester, 'Budget');
      await _tap(tester, 'Retirer le budget');
      await _tap(tester, 'Annuler');
      expect(bloc.state.eventDetails!.event.budget, 4550);
      await _tap(tester, 'Retirer le budget');
      await _tap(tester, 'Retirer');
      expect(bloc.state.eventDetails!.event.budget, isNull);
      await _tap(tester, 'Parcours');
      await _tap(tester, 'Ajouter une étape');
      expect(find.text('Réutiliser'), findsOneWidget);
      await tester.tap(find.byTooltip('Fermer').last);
      await tester.pumpAndSettle();
      await _tap(tester, 'Retour au récapitulatif');
      expect(bloc.published, 0);
      await _tap(tester, 'Publier');
      expect(bloc.published, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Un membre ne peut pas publier', (tester) async {
    final bloc = _Details(organizer: false);
    await _open(tester, bloc);
    await _tap(tester, 'Récapitulatif');
    expect(find.text('Publier'), findsNothing);
    expect(bloc.published, 0);
  });

  testWidgets(
    'Une date passée reste corrigeable sans autoriser la publication',
    (tester) async {
      final bloc = _Details(past: true);
      await _open(tester, bloc);
      await _tap(tester, 'Récapitulatif');
      expect(find.textContaining('Modifiez la date de départ'), findsOneWidget);
      await _tap(tester, 'Publier');
      expect(bloc.published, 0);
      await _tap(tester, 'Rendez-vous');
      expect(find.text('Modifier la sortie'), findsOneWidget);
    },
  );
}
