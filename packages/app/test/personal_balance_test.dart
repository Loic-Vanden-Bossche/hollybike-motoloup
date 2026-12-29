import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/details/personal_journey.dart';
import 'package:hollybike/event/widgets/expenses/expense_balance.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/offline_page.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:provider/provider.dart' show ListenableProvider;
import 'package:material_ui/material_ui.dart';

import 'event/expense_account.dart';
import 'event/visual_helpers.dart';

class _Expenses extends Fake implements EventRepository {
  final requests = <(int, SessionKey)>[];
  late Future<ExpenseStatement> Function() answer;

  @override
  Future<ExpenseStatement> expenseStatement(
    int id, {
    required SessionKey session,
  }) {
    requests.add((id, session));
    return answer();
  }
}

ExpenseStatement _statement(int net, {int owner = 1}) =>
    ExpenseStatement.fromJson({
      'me': owner,
      'manager': true,
      'paid': net > 0 ? net : 0,
      'share': net < 0 ? -net : 0,
      'members': [
        {'id': 1, 'name': 'Camille', 'active': true},
        {'id': 2, 'name': 'Léa', 'active': true},
        {'id': 3, 'name': 'Thomas', 'active': true},
      ],
      'entries': [
        if (net != 0)
          {
            'name': 'Café',
            'paid': net > 0 ? net : 0,
            'share': net < 0 ? -net : 0,
          },
      ],
      'transfers': [
        if (net < 0) {'from': 1, 'to': 2, 'amount': -net},
        if (net > 0) {'from': 2, 'to': 1, 'amount': net},
        {'from': 3, 'to': 2, 'amount': 9854},
      ],
    });

void main() {
  loadVisualFonts();
  late ExpenseAccount account;
  late _Expenses expenses;
  final details = EventDetails.empty().copyWith(
    event: Event.empty().copyWith(id: 19, status: EventStatusState.finished),
    callerParticipation: EventCallerParticipation(
      userId: 1,
      role: EventRole.member,
      joinedDateTime: DateTime(2026, 8, 15),
      journey: null,
      hasRecordedPositions: false,
    ),
  );

  setUp(() {
    account = ExpenseAccount();
    expenses = _Expenses();
    addTearDown(account.changes.close);
  });

  Widget overview(EventDetails event, {double scale = 1}) =>
      BlocProvider<AuthBloc>.value(
        value: account,
        child: RepositoryProvider<EventRepository>.value(
          value: expenses,
          child: MaterialApp(
            theme: scale > 1 ? HollyTheme.light : HollyTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: scale > 1,
              ),
              child: child!,
            ),
            home: Scaffold(
              body: ListView(
                children: [PersonalJourney(details: event, onPhotos: () {})],
              ),
            ),
          ),
        ),
      );

  testWidgets(
    'Le bilan ouvre uniquement la sauvegarde de ce membre, compte et sortie',
    (tester) async {
      expenses.answer = () async => _statement(0);
      final session = account.state.authSession!.key;
      final other = (
        host: session.host,
        email: session.email,
        deviceId: 'other',
      );
      Future<void> render(
        SessionKey key, {
        int owner = 1,
        int event = 19,
        bool saved = true,
      }) async {
        final library = OfflineLibrary(
          api: (_, [payload]) => throw UnimplementedError(),
          directory: () => throw UnimplementedError(),
          live: () async => false,
          session: key,
        )..ready = true;
        addTearDown(library.dispose);
        library.recordings.add(
          Recording(File(saved ? 'gps-1.ready' : 'gps-1.open'), {
            'event': event,
            'owner': owner,
            'name': 'La traversée',
          }, const []),
        );
        await tester.pumpWidget(
          ListenableProvider<OfflineLibrary?>.value(
            value: library,
            child: overview(details),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Trajet synchronisé'), findsNothing);
        expect(find.text('Carte de mon trajet'), findsNothing);
        expect(find.text('Équilibré'), findsOneWidget);
      }

      final pending = find.text('En attente d’envoi');
      await render(other);
      expect(pending, findsNothing);
      await render(session, owner: 2);
      expect(pending, findsNothing);
      await render(session, event: 20);
      expect(pending, findsNothing);
      await render(session, saved: false);
      expect(pending, findsNothing);
      await render(session);
      expect(find.text('Trajet sauvegardé sur ce téléphone'), findsOneWidget);
      await tester.tap(pending);
      await tester.pumpAndSettle();
      expect(tester.widget<OfflinePage>(find.byType(OfflinePage)).event, 19);
      expect(find.text('Reprendre l’envoi'), findsOneWidget);
      account.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(OfflinePage), findsNothing);
      expect(pending, findsNothing);
    },
  );

  testWidgets('Bilan même sans trace, copie explicite et privée du virement', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    addTearDown(tester.view.reset);
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(call.arguments['text']);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    expenses.answer = () async => _statement(-1205);
    await tester.pumpWidget(overview(details, scale: 1.65));
    await tester.pumpAndSettle();
    expect(find.textContaining('12,05'), findsOneWidget);
    expect(find.textContaining('Léa'), findsNothing);
    await tester.tap(find.text('À rembourser'));
    await tester.pumpAndSettle();
    expect(expenses.requests, [(19, account.state.authSession!.key)]);
    expect(find.text('À Léa'), findsOneWidget);
    expect(find.textContaining('Virements du groupe'), findsNothing);
    expect(find.textContaining('Thomas'), findsNothing);
    expect(find.textContaining('98,54'), findsNothing);
    expect(copied, isEmpty);
    for (final label in ['Copier le montant', 'Copier le destinataire']) {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
    expect(copied, ['12,05', 'Léa']);
    expect(find.text('Destinataire copié'), findsOneWidget);
    account.signOut();
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseBalance), findsNothing);
    expect(find.textContaining('12,05'), findsNothing);
    expect(find.text('Compte modifié · Fermer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Réception, actualisation et compte équilibré sans dépenses', (
    tester,
  ) async {
    expenses.answer = () async => _statement(1234);
    await tester.pumpWidget(overview(details));
    await tester.pumpAndSettle();
    await tester.tap(find.text('À recevoir'));
    await tester.pumpAndSettle();
    expect(find.text('De Léa'), findsOneWidget);
    expect(find.text('Copier mon nom'), findsOneWidget);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    expenses.answer = () async => _statement(0);
    await tester.pumpWidget(overview(details.copyWith()));
    await tester.pumpAndSettle();
    expect(expenses.requests, hasLength(2));
    await tester.tap(find.text('Équilibré'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Aucune dépense'), findsOneWidget);
    expect(find.text('Copier le montant'), findsNothing);
    expect(
      find.textContaining('Propositions après compensation'),
      findsNothing,
    );
  });

  testWidgets('Un autre membre ou un échec ne vaut jamais un solde nul', (
    tester,
  ) async {
    expenses.answer = () async => _statement(1234, owner: 2);
    await tester.pumpWidget(overview(details));
    await tester.pumpAndSettle();
    expect(find.text('À recevoir'), findsNothing);
    expect(find.textContaining('12,34'), findsNothing);
    expenses.answer = () async => throw StateError('offline');
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Équilibré'), findsNothing);
    expenses.answer = () async => _statement(-200);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('À rembourser'), findsOneWidget);
  });

  testWidgets(
    'Aucune requête hors du bilan ni réponse tardive après déconnexion',
    (tester) async {
      final pending = Completer<ExpenseStatement>();
      expenses.answer = () => pending.future;
      await tester.pumpWidget(
        overview(details.copyWith(callerParticipation: null)),
      );
      await tester.pumpWidget(
        overview(
          details.copyWith(
            event: details.event.copyWith(status: EventStatusState.now),
          ),
        ),
      );
      expect(expenses.requests, isEmpty);
      await tester.pumpWidget(overview(details));
      await tester.pumpWidget(overview(details));
      expect(expenses.requests, hasLength(1));
      account.signOut();
      await tester.pump();
      pending.complete(_statement(1234));
      await tester.pumpAndSettle();
      expect(find.textContaining('12,34'), findsNothing);
      expect(find.text('À recevoir'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
