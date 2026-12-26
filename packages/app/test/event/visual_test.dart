import 'visual_helpers.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/group/group_overview.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/widgets/details/event_summary_card.dart';
import 'package:hollybike/event/widgets/event_form/event_form_modal.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:material_ui/material_ui.dart';

class _Api extends Fake implements EventApi {
  _Api({required this.spent});
  final int spent;

  @override
  Future<EventSummary> getSummary(int eventId) async => EventSummary.fromJson({
    'participants': 16,
    'completedRiders': 14,
    'steps': 3,
    'photos': 48,
    'openRecordings': 0,
    'plannedMeters': 127400,
    'elevationGainMeters': 1860,
    'recordedMeters': 1762200,
    'recordedSeconds': 197400,
    'finances': {'spent': spent, 'budget': 42000},
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  for (final (width, light, scale) in [
    (360, false, 1.0),
    (360, true, 1.0),
    (412, true, 1.0),
    (320, true, 1.35),
  ]) {
    final mode = light ? 'day' : 'night';
    testWidgets('Sortie à $width px, échelle $scale, $mode', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 800);
      addTearDown(tester.view.reset);
      final theme = light ? HollyTheme.light : HollyTheme.dark;
      final key = GlobalKey();
      final spent = width == 320 ? 123456789 : 36750;
      Future<void> render(String name, Widget child) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: RepositoryProvider.value(
              value: EventRepository(eventApi: _Api(spent: spent)),
              child: MaterialApp(
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                supportedLocales: const [Locale('fr', 'FR')],
                debugShowCheckedModeBanner: false,
                theme: theme,
                home: Builder(
                  builder: (context) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      alwaysUse24HourFormat: true,
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: Scaffold(
                      backgroundColor: theme.colorScheme.primary,
                      body: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await capture(tester, key, '$name-$width-$mode');
      }

      final initial = EventDetails.empty();
      final details = initial.copyWith(
        event: initial.event.copyWith(status: EventStatusState.finished),
      );
      await render(
        'bilan',
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              EventSummaryCard(
                details: details,
                onParticipants: () {},
                onPhotos: () {},
              ),
              EmptyStatePlaceholder(
                title: 'Aucun commentaire',
                subtitle: 'Partagez un souvenir de la sortie.',
                icon: Icons.chat_bubble_outline,
                actionLabel: 'Ajouter un commentaire',
                actionIcon: Icons.add,
                onAction: () {},
              ),
            ],
          ),
        ),
      );
      expect(find.text('Bilan de la sortie'), findsOneWidget);
      expect(find.text('Bilan du groupe'), findsOneWidget);
      expect(find.text('Participants avec un trajet'), findsNothing);
      expect(find.text('Budget restant'), findsNothing);
      await render(
        'bilan-groupe',
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: GroupOverview(
            details: details,
            report: await _Api(spent: spent).getSummary(details.event.id),
            onOwner: () {},
            shortcuts: const [],
          ),
        ),
      );
      expect(find.text('14 sur 16'), findsOneWidget);
      expect(find.text('54 h 50 min'), findsNothing);
      expect(find.text(formatEventMoney(spent)), findsNothing);
      await tester.ensureVisible(find.text('Participants avec un trajet'));
      await tester.tap(find.text('Participants avec un trajet'));
      await tester.pumpAndSettle();
      expect(find.text('54 h 50 min'), findsOneWidget);
      final budget = find.text(
        spent > 42000 ? 'Budget dépassé de' : 'Budget restant',
      );
      await tester.ensureVisible(budget);
      await tester.tap(budget);
      await tester.pumpAndSettle();
      expect(find.text(formatEventMoney(spent)), findsOneWidget);
      expect(
        find.text(formatEventMoney(42000 - spent)),
        findsNWidgets(spent > 42000 ? 1 : 2),
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.ensureVisible(find.text('Solde'));
      await tester.pumpAndSettle();
      await capture(tester, key, 'budget-$width-$mode');
      await render(
        'creation',
        EventFormModal(
          onSubmit: (_) async => true,
          submitButtonText: 'Enregistrer',
        ),
      );
      await tester.tap(find.text('Définir une durée'));
      await tester.pumpAndSettle();
      expect(find.text('Heure de fin'), findsOneWidget);
      await capture(tester, key, 'duree-$width-$mode');
    });
  }
}
