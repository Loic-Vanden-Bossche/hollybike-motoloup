import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/widgets/expenses/expenses_preview_card.dart';
import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:hollybike/event/widgets/expenses/add_expense_modal.dart';
import 'package:hollybike/event/widgets/expenses/expense_balance.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/expense_account.dart';
import 'event/visual_helpers.dart';

ExpenseStatement sample({bool manager = true}) => ExpenseStatement.fromJson({
  'me': 1,
  'manager': manager,
  'paid': 6000,
  'share': 1750,
  'members': [
    {'id': 1, 'name': 'Camille', 'active': true},
    {'id': 2, 'name': 'Thomas', 'active': true},
    {'id': 3, 'name': 'Julie', 'active': true},
  ],
  'entries': [
    {'name': 'Déjeuner au col', 'paid': 6000, 'share': 1750},
  ],
  'transfers': [
    {'from': 2, 'to': 1, 'amount': 2750},
    {'from': 3, 'to': 1, 'amount': 1500},
  ],
});

class _Participants extends Fake implements EventParticipationRepository {}

class _Api extends Fake implements EventApi {
  ExpenseDraft? submitted;
  EventExpense? expense;
  int statements = 0;
  @override
  Future<EventDetails> getEventDetails(int id) async => EventDetails.empty()
      .copyWith(expenses: [?expense], totalExpense: expense?.amount ?? 0);

  @override
  Future<ExpenseStatement> expenseStatement(
    int eventId, {
    required SessionKey session,
  }) async {
    statements++;
    if (statements == 2) throw StateError('offline');
    final saved = submitted != null;
    return ExpenseStatement.fromJson({
      'me': 1,
      'manager': true,
      'paid': saved ? 1001 : 0,
      'share': saved ? 334 : 0,
      'members': [
        for (final m in sample().members.entries)
          {'id': m.key, 'name': m.value, 'active': true},
      ],
      'entries': [
        if (saved) {'name': 'Café', 'paid': 1001, 'share': 334},
      ],
      'transfers': [
        if (saved) ...[
          {'from': 2, 'to': 1, 'amount': 334},
          {'from': 3, 'to': 1, 'amount': 333},
        ],
      ],
    });
  }

  @override
  Future<EventExpense> saveExpense(
    int eventId,
    ExpenseDraft draft, {
    int? id,
  }) async {
    submitted = draft;
    return expense = EventExpense(
      id: id ?? 4,
      name: draft.name,
      amount: draft.amount,
      split: draft.split,
      date: DateTime.now(),
    );
  }
}

void main() {
  loadVisualFonts();
  for (final (input, cents) in [
    ('25', 2500),
    ('25.50', 2550),
    ('25,50', 2550),
  ]) {
    testWidgets('Montant en euros · $input', (t) async {
      ExpenseDraft? submitted;
      await t.pumpWidget(
        MaterialApp(
          home: AddExpenseModal(
            statement: sample(),
            save: (draft) async {
              submitted = draft;
            },
          ),
        ),
      );
      await t.enterText(
        find.widgetWithText(TextField, 'Nom de la dépense'),
        'Déjeuner',
      );
      await t.enterText(find.widgetWithText(TextField, 'Montant total'), input);
      await t.pumpAndSettle();
      expect(find.textContaining('Total · 25'), findsOneWidget);
      await t.tap(find.text('Enregistrer'));
      await t.pumpAndSettle();
      expect(submitted?.amount, cents);
    });
  }
  test('Une dépense historique ne crée pas de dette. Les centimes suivent les identifiants.', () {
    final item = EventExpense.fromJson({
      'id': 1,
      'name': 'Parking',
      'date': '2026-03-05T00:00:00Z',
      'amount': 1001,
    });
    expect(item.split, isNull);
    final shares = ExpenseSplit.divide(1001, [2, 3, 1]);
    expect(shares, {1: 334, 2: 334, 3: 333});
    final split = ExpenseSplit(SplitMode.equal, 3, shares);
    expect(ExpenseSplit.fromJson(split.toJson()).shares, shares);
  });
  testWidgets(
    'Sortie → créer une dépense → mettre à jour le budget et recharger les remboursements',
    (tester) async {
      tester.view.physicalSize = const Size(340, 750);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final account = ExpenseAccount();
      addTearDown(account.changes.close);
      final api = _Api();
      final repository = EventRepository(eventApi: api);
      final details = EventDetailsBloc(
        eventId: 1,
        eventRepository: repository,
        eventParticipationRepository: _Participants(),
      );
      details.add(SubscribeToEvent());
      await repository.fetchEventDetails(1);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepositoryProvider.value(
          value: repository,
          child: MultiBlocProvider(
            providers: [
              BlocProvider<AuthBloc>.value(value: account),
              BlocProvider<EventDetailsBloc>(create: (_) => details),
            ],
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                theme: HollyTheme.dark,
                debugShowCheckedModeBanner: false,
                home: Scaffold(
                  body: Builder(
                    builder: (context) => TextButton(
                      onPressed: () => ExpensesPreviewCard.open(context, 1),
                      child: const Text('Ouvrir'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nom de la dépense'),
        'Café',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Montant total'),
        '10,01',
      );
      await tester.tap(find.text('Parts égales'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(api.submitted!.split.shares, {1: 334, 2: 334, 3: 333});
      expect(api.statements, 2);
      expect(details.state.eventDetails?.totalExpense, 1001);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Bilan indisponible · Réessayer'));
      await tester.pumpAndSettle();
      expect(api.statements, 3);
      expect(find.textContaining('6,67'), findsOneWidget);
      expect(find.text('Copier mon nom'), findsOneWidget);
      expect(find.text('Copier le montant'), findsNWidgets(2));
      await capture(tester, key, 'expense-sheet');
      await tester.scrollUntilVisible(
        find.text('Café'),
        200,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Café'), findsOneWidget);
      final actions = find.byTooltip('Actions de la dépense · Café');
      await tester.ensureVisible(actions);
      await tester.pumpAndSettle();
      await tester.tap(actions);
      await tester.pumpAndSettle();
      expect(find.text('Ajouter un justificatif'), findsOneWidget);
      await capture(tester, key, 'expense-actions');
      await tester.tap(find.text('Supprimer'));
      await tester.pumpAndSettle();
      expect(find.text('Supprimer la dépense ?'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(details.state.eventDetails?.totalExpense, 1001);
      expect(find.text('Café'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('Ajouter'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(details.isClosed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  for (final theme in ['night', 'day', 'large']) {
    testWidgets('Bilan et répartition · $theme', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = theme == 'large'
          ? const Size(320, 640)
          : const Size(390, 844);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      Future<void> show(Widget widget) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: theme == 'day' ? HollyTheme.light : HollyTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(theme == 'large' ? 1.5 : 1),
                ),
                child: child!,
              ),
              home: widget,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [ExpenseBalance(data: sample(manager: theme != 'day'))],
          ),
        ),
      );
      expect(find.text('À recevoir'), findsOneWidget);
      for (final amount in ['42,50', '15,00', '27,50']) {
        expect(find.textContaining(amount), findsOneWidget);
      }
      expect(find.text('De Thomas'), findsOneWidget);
      expect(
        find.textContaining('Virements du groupe'),
        theme == 'day' ? findsNothing : findsOneWidget,
      );
      await capture(tester, key, 'balance-$theme');
      final expense = EventExpense(
        id: 1,
        name: 'Déjeuner au col',
        date: DateTime.now(),
        amount: 6000,
        split: const ExpenseSplit(SplitMode.custom, 1, {
          1: 1750,
          2: 2750,
          3: 1500,
        }),
      );
      ExpenseDraft? submitted;
      await show(
        AddExpenseModal(
          statement: sample(),
          expense: expense,
          save: (draft) async {
            submitted = draft;
          },
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Part de Julie'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await capture(tester, key, 'shares-$theme');
      final julie = find.widgetWithText(TextField, 'Part de Julie');
      await tester.enterText(julie, '14,99');
      await tester.pumpAndSettle();
      expect(find.textContaining('Reste à répartir'), findsOneWidget);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(submitted, isNull);
      await tester.enterText(julie, '15');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(submitted!.split.shares, expense.split!.shares);
      expect(submitted!.split.payer, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
