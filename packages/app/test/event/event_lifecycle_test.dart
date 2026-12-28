import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/widgets/details/event_summary_card.dart';
import 'package:hollybike/event/widgets/event_form/event_form_modal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/types/euros.dart';
import 'package:hollybike/event/widgets/expenses/edit_budget_modal.dart';
import 'package:material_ui/material_ui.dart';

class _SummaryApi extends Fake implements EventApi {
  int calls = 0;

  @override
  Future<EventSummary> getSummary(int eventId) async {
    if (++calls == 1) throw StateError('offline');
    return EventSummary.fromJson({
      'participants': 3,
      'completedRiders': 2,
      'steps': 2,
      'photos': 5,
      'openRecordings': 0,
    });
  }
}

void main() {
  testWidgets(
    'Bilan indisponible puis actualisé sans finances pour un membre',
    (tester) async {
      final api = _SummaryApi();
      var visits = 0;
      final details = EventDetails.empty();
      await tester.pumpWidget(
        RepositoryProvider.value(
          value: EventRepository(eventApi: api),
          child: MaterialApp(
            home: Scaffold(
              body: EventSummaryCard(
                onParticipants: () => visits++,
                details: details.copyWith(
                  event: details.event.copyWith(
                    status: EventStatusState.finished,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Données indisponibles'), findsOneWidget);
      await tester.tap(find.text('Bilan du groupe'));
      expect(visits, 1);
      await tester.tap(find.byTooltip('Actualiser'));
      await tester.pumpAndSettle();
      expect(find.text('Bilan de la sortie'), findsOneWidget);
      expect(find.text('Participants avec un trajet'), findsNothing);
      expect(find.text('2 sur 3'), findsNothing);
      await tester.tap(find.text('Bilan du groupe'));
      expect(visits, 2);
      expect(find.text('Enregistrements ouverts'), findsNothing);
      expect(find.textContaining('Dépenses'), findsNothing);
      expect(api.calls, 2);
    },
  );

  testWidgets('Sortie, la croix et le retour protègent le même brouillon', (
    t,
  ) async {
    final sent = <EventFormData>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                enableDrag: false,
                isDismissible: false,
                builder: (_) => EventFormModal(
                  onSubmit: (data) async {
                    sent.add(data);
                    return true;
                  },
                  submitButtonText: 'Créer',
                  canEditDates: false,
                  initialData: EventFormData(
                    name: 'Vercors',
                    description: null,
                    startDate: DateTime(2027, 3, 7),
                    endDate: null,
                  ),
                ),
              ),
              child: const Text('Modifier'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(Finder item) async {
      await t.tap(item);
      await t.pumpAndSettle();
    }

    final open = find.text('Modifier');
    final close = find.byTooltip('Fermer');
    final name = find.byType(TextFormField).first;
    await tap(open);
    await t.enterText(name, 'Alpes');
    await t.enterText(name, 'Vercors');
    await tap(close);
    expect(find.byType(EventFormModal), findsNothing);
    await tap(open);
    await t.enterText(name, 'Alpes');
    await tap(close);
    expect(find.text('Continuer la saisie'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Alpes'), findsOneWidget);
    expect(sent, isEmpty);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(find.text('Enregistrer'));
    expect(sent.single.name, 'Alpes');
    expect(find.byType(EventFormModal), findsNothing);
  });

  testWidgets(
    'Le formulaire conserve la saisie après une erreur et refuse un double envoi',
    (tester) async {
      final result = Completer<bool>();
      var submissions = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EventFormModal(
              onSubmit: (_) {
                submissions++;
                return result.future;
              },
              submitButtonText: 'Enregistrer',
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byType(TextFormField).first,
        'Lac et montagne',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.tap(find.text('Enregistrer'));
      await tester.pump();
      expect(submissions, 1);
      result.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Lac et montagne'), findsOneWidget);
      expect(find.text('Enregistrer'), findsOneWidget);
    },
  );

  test(
    'Dates locales et UTC conservent le même instant en été et en hiver',
    () {
      for (final month in [1, 7]) {
        final local = DateTime(2027, month, 5, 10, 30);
        final form = EventFormData(
          name: 'Alpes',
          description: null,
          startDate: local,
          endDate: local.add(const Duration(hours: 2)),
          budget: 4550,
        );
        final json = form.toJson();
        expect(json['start_date'], local.toUtc().toIso8601String());
        expect(DateTime.parse(json['start_date']).toLocal(), local);
        expect(json['end_date'], form.endDate!.toUtc().toIso8601String());
        expect(json['budget'], 4550);
      }
    },
  );

  test('Un inscrit ne peut pas se réinscrire pendant une sortie', () {
    final details = EventDetails.empty();
    final live = details.copyWith(
      event: details.event.copyWith(status: EventStatusState.now, budget: 4550),
    );
    expect(live.event.toMinimalEvent().budget, 4550);
    expect(live.canJoin, isTrue);
    final joined = live.copyWith(
      callerParticipation: EventCallerParticipation(
        userId: 12,
        role: EventRole.member,
        joinedDateTime: DateTime.utc(2027),
        hasRecordedPositions: false,
        isImagesPublic: true,
        journey: null,
      ),
    );
    expect(joined.canJoin, isFalse);
  });

  test('Le bilan distingue les informations masquées, absentes et à zéro', () {
    final data = <String, dynamic>{
      'participants': 8,
      'completedRiders': 5,
      'steps': 2,
      'photos': 16,
      'openRecordings': 1,
      'recordedMeters': 10200.0,
      'recordedSeconds': 3635,
    };
    final member = EventSummary.fromJson(data);
    expect(member.spent, isNull);
    expect(member.balance, isNull);
    expect(member.recordedDistance, '10,2 km');
    expect(member.recordedDuration, '1 h 0 min 35 s');
    final admin = EventSummary.fromJson({
      ...data,
      'finances': {'spent': 1250, 'budget': 4550},
    });
    expect(admin.balance, 3300);
    expect(
      EventSummary.fromJson({
        ...data,
        'finances': {'spent': 0},
      }).spent,
      0,
    );
  });

  test('Le montant reste en centimes et le champ accepte une suppression', () {
    for (final amount in [0, 1, 99, 4550, 2147483647]) {
      expect(euroCents(editableEuros(amount)), amount);
    }
    expect(euroCents('2147483648'), isNull);
    expect(editableEuros(null), '');
  });

  for (final (input, cents) in [
    ('25', 2500),
    ('25.50', 2550),
    ('25,50', 2550),
  ]) {
    testWidgets('Le budget accepte $input en euros', (t) async {
      int? saved;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EditBudgetModal(
              addMode: true,
              onBudgetChange: (value) => saved = value,
            ),
          ),
        ),
      );
      await t.enterText(find.byType(TextFormField), input);
      await t.tap(find.text('Ajouter'));
      await t.pump();
      expect(saved, cents);
    });
  }

  testWidgets('Modifier un budget de 45,50 € conserve les centimes', (
    tester,
  ) async {
    int? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditBudgetModal(
            budget: 4550,
            onBudgetChange: (value) => saved = value,
          ),
        ),
      ),
    );
    expect(find.textContaining('45,50'), findsOneWidget);
    await tester.tap(find.text('Modifier'));
    await tester.pump();
    expect(saved, 4550);
  });
}
