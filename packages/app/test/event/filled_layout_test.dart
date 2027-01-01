import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_bloc.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_event.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_state.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/journey/timeline/journey_timeline.dart';
import 'package:hollybike/event/widgets/details/event_details_description.dart';
import 'package:hollybike/event/widgets/details/event_details_header.dart';
import 'package:hollybike/event/widgets/event_preview_card/event_preview_card.dart';
import 'package:hollybike/event/widgets/event_cover.dart';
import 'package:hollybike/event/widgets/events_list/events_list.dart';
import 'package:hollybike/event/widgets/journey/journey_preview_card.dart';
import 'package:hollybike/journey/type/journey.dart';
import 'package:hollybike/journey/widgets/journey_library_card.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/profile/widgets/profile_banner/profile_banner.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

class _Position extends Fake implements MyPositionBloc {
  @override
  MyPositionState get state => const MyPositionState();
  @override
  Stream<MyPositionState> get stream => const Stream.empty();
}

class _Steps extends Fake implements EventJourneyBloc {
  final actions = <EventJourneyEvent>[];
  @override
  void add(EventJourneyEvent event) => actions.add(event);

  @override
  EventJourneyState get state => EventJourneyInitial();
  @override
  Stream<EventJourneyState> get stream => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  testWidgets('Description courte, absente ou remplacée', (tester) async {
    Future<void> show(String? text) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: EventDetailsDescription(description: text),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show('Rendez-vous au lac.');
    expect(find.text('Lire la suite'), findsNothing);
    await show('Itinéraire et consignes de sécurité. ' * 16);
    await tester.tap(find.text('Lire la suite'));
    await tester.pumpAndSettle();
    expect(find.text('Réduire'), findsOneWidget);
    await show('Repères à la sortie du village. ' * 20);
    expect(find.text('Lire la suite'), findsOneWidget);
    await show(null);
    expect(find.byType(InkWell), findsNothing);
  });
  final event = MinimalEvent.empty().copyWith(
    id: 8,
    name: 'Roselend et Iseran • La grande traversée',
    startDate: DateTime(2026, 8, 8, 8),
    status: EventStatusState.finished,
    description: 'Depuis Albertville, on traverse le Beaufortain et le Cormet de Roselend. Déjeuner à Bourg-Saint-Maurice avant de rejoindre le col de l’Iseran.',
    participantsCount: 10,
    distance: 144292,
    budget: 230,
  );
  final journey = Journey(
    id: 8,
    name: 'Le toit de la Vanoise',
    file: null,
    createdAt: event.startDate,
    creator: MinimalUser.empty(),
    start: null,
    end: null,
    destination: null,
    totalDistance: 81803,
    minElevation: 808,
    maxElevation: 2762,
    totalElevationGain: 2228,
    totalElevationLoss: 1665,
  );
  for (final timeline in [true, false]) {
    testWidgets(
      'Step actions keep names and confirm removal · timeline $timeline',
      (t) async {
        final bloc = _Steps();
        final expectedName = timeline ? 'Retour par le lac' : 'Étape 2';
        final key = GlobalKey();
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(timeline ? 390 : 320, 844);
        addTearDown(t.view.reset);
        final initial = EventDetails.empty();
        final details = initial.copyWith(
          event: initial.event.copyWith(
            id: 21,
            name: 'Entre les lacs',
            status: EventStatusState.scheduled,
          ),
          journeySteps: [
            for (int i = 1; i <= 2; i++)
              EventJourneyStep(
                id: i,
                journeyId: journey.id,
                name: i == 1
                    ? 'Montée au col'
                    : (timeline ? expectedName : '  '),
                position: i * 10,
                isCurrent: i == 1,
                journey: journey.toMinimalJourney(),
              ),
          ],
          callerParticipation: EventCallerParticipation(
            userId: 7,
            role: EventRole.organizer,
            joinedDateTime: DateTime(2026, 8, 8),
            journey: null,
            hasRecordedPositions: false,
          ),
        );
        await t.pumpWidget(
          BlocProvider<EventJourneyBloc>.value(
            value: bloc,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: timeline ? HollyTheme.dark : HollyTheme.light,
              builder: (_, child) => RepaintBoundary(key: key, child: child),
              home: Scaffold(
                appBar: AppBar(title: Text(details.event.name)),
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: timeline
                      ? JourneyTimeline(
                          eventDetails: details,
                          onViewOnMap: (_) {},
                        )
                      : JourneyPreviewCard(
                          eventDetails: details,
                          canAddJourney: true,
                          onViewOnMap: (_) {},
                        ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        Future<void> tap(Finder f) async {
          await t.ensureVisible(f);
          await t.pumpAndSettle();
          await t.tap(f);
          await t.pumpAndSettle();
        }

        final actions = find.byTooltip('Actions de l’étape').last;
        await tap(actions);
        expect(find.text('Définir comme actuelle'), findsOneWidget);
        if (timeline) await capture(t, key, 'etapes-options');
        await tap(find.text('Renommer'));
        expect(find.text(expectedName), findsNWidgets(2));
        await t.enterText(find.byType(TextField), '   ');
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
        expect(find.text('Nom de l’étape'), findsOneWidget);
        expect(bloc.actions, isEmpty);
        await t.enterText(find.byType(TextField), 'Retour au village');
        await t.pumpAndSettle();
        if (timeline) await capture(t, key, 'etapes-nom');
        await tap(find.text('Valider'));
        final rename = bloc.actions.single as RenameJourneyStepInEvent;
        expect(
          (rename.eventId, rename.stepId, rename.name),
          (21, 2, 'Retour au village'),
        );
        await tap(actions);
        await tap(find.text('Retirer'));
        expect(find.textContaining('« $expectedName »'), findsOneWidget);
        if (timeline) await capture(t, key, 'etapes-retrait');
        await tap(find.text('Annuler'));
        expect(bloc.actions, hasLength(1));
        await tap(actions);
        await tap(find.text('Retirer'));
        await tap(find.text('Retirer'));
        expect((bloc.actions.last as RemoveJourneyStepFromEvent).stepId, 2);
      },
    );
  }
  exerciseLayouts(
    [
      event,
      event.copyWith(id: 9, name: 'Pau', budget: null, distance: null),
      event.copyWith(
        id: 10,
        name: 'La Corniche d’Or à moto',
        status: EventStatusState.canceled,
      ),
    ],
    [journey],
    [
      EventJourneyStep(
        id: 1,
        journeyId: journey.id,
        name: journey.name,
        position: 1,
        isCurrent: true,
        journey: journey.toMinimalJourney(),
      ),
    ],
  );
}

void exerciseLayouts(
  List<MinimalEvent> events,
  List<Journey> journeys,
  List<EventJourneyStep> steps, {
  Future<void> Function(WidgetTester)? prepare,
}) {
  for (final (width, scale, dark) in [
    (390, 1.0, false),
    (360, 1.0, true),
    (320, 1.5, false),
    (320, 2.0, true),
  ]) {
    final mode = dark ? 'night' : 'day';
    testWidgets('Sorties peuplées · $width · $scale · $mode', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 840);
      addTearDown(tester.view.reset);
      await prepare?.call(tester);
      final key = GlobalKey();
      final theme = dark ? HollyTheme.dark : HollyTheme.light;
      Future<void> render(String name, Widget child) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MultiBlocProvider(
              providers: [
                BlocProvider<MyPositionBloc>.value(value: _Position()),
                BlocProvider<EventJourneyBloc>.value(value: _Steps()),
              ],
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: theme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: scale == 2,
                  ),
                  child: child!,
                ),
                home: Scaffold(
                  backgroundColor: theme.colorScheme.primary,
                  body: child,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await capture(tester, key, '$name-$width-$mode');
        expect(tester.takeException(), isNull);
      }

      final event = events.firstWhere((e) => e.id == 8);
      await render(
        'liste',
        EventsList(
          events: events,
          onNextPageRequested: () {},
          onRefreshRequested: () {},
          hasMore: false,
        ),
      );
      final scroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text(events.last.name),
        440,
        scrollable: scroll,
        maxScrolls: 100,
      );
      await tester.pumpAndSettle();
      expect(find.text(events.last.name), findsOneWidget);
      int? selectedStep;
      await render(
        'fiche',
        SingleChildScrollView(
          child: Column(
            children: [
              EventDetailsHeader(
                animate: true,
                event: event,
                uniqueKey: 'example',
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: EventDetailsDescription(description: event.description),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: JourneyPreviewCard(
                  eventDetails: EventDetails.empty().copyWith(
                    journeySteps: steps,
                  ),
                  canAddJourney: false,
                  onViewOnMap: (id) => selectedStep = id,
                ),
              ),
            ],
          ),
        ),
      );
      final title = find.text(event.name);
      final date = find.byIcon(Icons.calendar_today_rounded);
      expect(
        tester.getBottomLeft(date).dy,
        lessThan(tester.getTopLeft(title).dy),
      );
      expect(tester.widget<Text>(title).maxLines, isNull);
      final description = find.byType(EventDetailsDescription);
      final height = tester.getSize(description).height;
      await tester.tap(find.text('Lire la suite'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.getSize(description).height, greaterThan(height));
      await tester.ensureVisible(find.text('Réduire'));
      await tester.tap(find.text('Réduire'));
      await tester.pumpAndSettle();
      expect(tester.getSize(description).height, closeTo(height, .1));
      final active = steps.firstWhere((s) => s.isCurrent);
      final step = find.text(active.name!);
      await tester.ensureVisible(step);
      await tester.pumpAndSettle();
      await tester.tap(step);
      await tester.pumpAndSettle();
      await capture(tester, key, 'carte-$width-$mode');
      expect(find.textContaining('null m'), findsNothing);
      await tester.tap(find.text('Voir sur la carte'));
      await tester.pumpAndSettle();
      expect(selectedStep, active.id);
      expect(find.text('Voir sur la carte'), findsNothing);
      await render(
        'trajets',
        ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final j in journeys)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: JourneyLibraryCard(journey: j, onSelected: (_) {}),
              ),
          ],
        ),
      );
      await tester.scrollUntilVisible(
        find.text(journeys.last.name),
        350,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 100,
      );
      await tester.pumpAndSettle();
      final long = event.copyWith(
        name:
            '${event.name} — Les grands cols du Beaufortain et la descente vers la vallée de la Maurienne',
        budget: 123456789,
        participantsCount: 1234,
      );
      await render(
        'long',
        SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Builder(
              builder: (context) => EventPreviewCard(
                event: long,
                onTap: (tag) {
                  Navigator.of(context).push(
                    PageRouteBuilder<void>(
                      pageBuilder: (_, _, _) => Scaffold(
                        body: SingleChildScrollView(
                          child: EventDetailsHeader(
                            animate: true,
                            event: long,
                            uniqueKey: tag,
                          ),
                        ),
                      ),
                      transitionsBuilder: eventDetailsTransition,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text(long.name));
      await tester.pump();
      for (final ms in [50, 100, 110]) {
        await tester.pump(Duration(milliseconds: ms));
        expect(tester.takeException(), isNull);
        if (width == 390) {
          await capture(tester, key, 'envol-$ms-$width-$mode');
        }
      }
      await tester.pumpAndSettle();
      expect(find.text(long.name), findsOneWidget);
      await tester.ensureVisible(find.text(long.name));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text(long.name))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(find.byType(EventPreviewCard), findsOneWidget);
      await render(
        'profil',
        SingleChildScrollView(
          child: Column(
            children: [
              ProfileBanner(
                profile: MinimalUser.empty().copyWith(
                  username: 'Anne-Charlotte du Beaufortain',
                  role: 'Coordinatrice des sorties en montagne',
                ),
                association: const Association(
                  id: 1,
                  name: 'HollyBike',
                  status: 'Enabled',
                ),
                email: 'anne-charlotte.du-beaufortain@example.org',
                canEdit: true,
              ),
              const RiderEntry(owner: 1),
            ],
          ),
        ),
      );
      for (final tab in RiderTab.values) {
        expect(find.text(tab.label), findsOneWidget);
      }
    });
  }
}
