import 'dart:async';
import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/app/route_motion.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_bloc.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_event.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_state.dart';
import 'package:hollybike/event/widgets/journey/timeline/timeline_node_circle.dart';
import 'package:hollybike/event/widgets/journey/timeline/timeline_step_state.dart';
import 'package:hollybike/event/widgets/journey/upload_journey_modal.dart';
import 'package:hollybike/event/widgets/pulsing_dot.dart';
import 'package:hollybike/shared/widgets/loading_placeholders/gradient_loading_placeholder.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

class _Import extends Fake implements EventJourneyBloc {
  final changes = StreamController<EventJourneyState>.broadcast();
  int calls = 0;
  @override
  EventJourneyState get state => EventJourneyInitial();
  @override
  Stream<EventJourneyState> get stream => changes.stream;
  @override
  void add(EventJourneyEvent event) {
    calls++;
    changes.add(EventJourneyCreationInProgress(state));
  }
}

void main() {
  loadVisualFonts();
  testWidgets(
    'Les boucles décoratives s’arrêtent quand la réduction des animations est activée',
    (tester) async {
      Widget scene(bool reduced) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: const Column(
            children: [
              PulsingDot(size: 12, color: Colors.teal),
              SizedBox.square(
                dimension: 14,
                child: TimelineNodeCircle(stepState: TimelineStepState.current),
              ),
              SizedBox(
                width: 48,
                height: 24,
                child: GradientLoadingPlaceholder(),
              ),
            ],
          ),
        ),
      );
      await tester.pumpWidget(scene(false));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(scene(true));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 1),
      );
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(scene(false));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Une transition inversée suit la route et disparaît en mouvement réduit',
    (tester) async {
      final animation = AnimationController(vsync: tester, value: .45);
      addTearDown(animation.dispose);
      Widget scene(bool reduced) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Builder(
            builder: (context) => pageTransition(
              context,
              animation,
              kAlwaysDismissedAnimation,
              const Text('Trajet'),
            ),
          ),
        ),
      );
      await tester.pumpWidget(scene(false));
      final title = find.text('Trajet');
      final halfway = tester.getTopLeft(title);
      animation.value = 1;
      await tester.pump();
      final arrived = tester.getTopLeft(title);
      expect(halfway.dy, greaterThan(arrived.dy));
      animation.value = .45;
      await tester.pump();
      expect(tester.getTopLeft(title), halfway);
      await tester.pumpWidget(scene(true));
      expect(tester.getTopLeft(title), arrived);
    },
  );

  for (final success in [true, false]) {
    testWidgets(
      'Import synchronisé sur les étapes réelles, succès = $success',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final bloc = _Import();
        addTearDown(bloc.changes.close);
        final key = GlobalKey();
        bool? result;
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: success ? HollyTheme.dark : HollyTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(1.45)),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: FilledButton(
                      onPressed: () async {
                        result = await showDialog<bool>(
                          barrierDismissible: false,
                          context: context,
                          builder: (_) => BlocProvider<EventJourneyBloc>.value(
                            value: bloc,
                            child: UploadJourneyModal(
                              request: UploadJourneyFileToEvent(
                                eventId: 1,
                                name: 'Balade',
                                stepName: null,
                                file: File('trace.gpx'),
                              ),
                            ),
                          ),
                        );
                      },
                      child: const Text('Importer'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Importer'));
        await tester.pumpAndSettle();
        expect(bloc.calls, 1);
        expect(find.text('Création du parcours'), findsOneWidget);
        bloc.changes.add(EventJourneyUploadInProgress(bloc.state));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 3));
        expect(find.text('Envoi du fichier'), findsOneWidget);
        await capture(tester, key, success ? 'import-night' : 'import-day');
        if (success) {
          bloc.changes.add(EventJourneyUploadSuccess(bloc.state));
          await tester.pumpAndSettle();
          expect(find.text('Ajout à la sortie'), findsOneWidget);
        }
        bloc.changes.add(
          success
              ? EventJourneyCreationSuccess(bloc.state)
              : EventJourneyOperationFailure(
                  bloc.state,
                  errorMessage: 'Erreur',
                ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pumpAndSettle();
        expect(result, success);
        expect(find.byType(UploadJourneyModal), findsNothing);
        expect(find.text('Importer'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
