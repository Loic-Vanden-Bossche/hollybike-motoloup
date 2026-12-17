import 'visual_helpers.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/widgets/details/event_summary_card.dart';
import 'package:hollybike/event/widgets/event_form/event_form_modal.dart';
import 'package:hollybike/theme/bloc/theme_bloc.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:material_ui/material_ui.dart';

class _Api extends Fake implements EventApi {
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
    'finances': {'spent': 36750, 'budget': 42000},
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  for (final (width, light, scale) in [
    (360, false, 1.0),
    (412, true, 1.0),
    (320, true, 1.35),
  ]) {
    testWidgets('Sortie à $width px, échelle $scale', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 800);
      addTearDown(tester.view.reset);
      final bloc = ThemeBloc();
      addTearDown(bloc.close);
      if (light) {
        bloc.add(ThemeSwitch());
        await tester.pump();
      }
      final theme = bloc.getThemeData;
      final key = GlobalKey();
      Future<void> render(String name, Widget child) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: RepositoryProvider.value(
              value: EventRepository(eventApi: _Api()),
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
        await capture(tester, key, '$name-$width');
      }

      final details = EventDetails.empty();
      await render(
        'bilan',
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              EventSummaryCard(
                details: details.copyWith(
                  event: details.event.copyWith(
                    status: EventStatusState.finished,
                  ),
                ),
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
      await capture(tester, key, 'duree-$width');
    });
  }
}
