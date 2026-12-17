import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/journey/service/journey_repository.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/screens/event_details_screen.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/participation/event_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/details/event_join_button.dart';
import 'package:hollybike/event/widgets/details/event_participations_preview.dart';
import 'package:hollybike/event/widgets/details/status/event_details_status.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

class _Journeys extends Fake implements JourneyRepository {}

class _Events extends Fake implements EventRepository {}

class _Details extends Fake implements EventDetailsBloc {
  _Details(EventDetails details)
    : state = EventDetailsState(eventDetails: details);
  @override
  final EventDetailsState state;
  @override
  Stream<EventDetailsState> get stream => Stream.value(state);
  @override
  void add(EventDetailsEvent event) {}
}

class _Position extends Fake implements MyPositionBloc {
  @override
  MyPositionState get state => const MyPositionState();
  @override
  Stream<MyPositionState> get stream => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  exerciseDetails(
    Event.empty().copyWith(
      id: 18,
      name: 'La dernière balade de l’année',
      startDate: DateTime.now().add(const Duration(days: 9)),
      description: 'Rendez-vous à Chambéry avec le plein fait. Sortie courte en direction du lac puis goûter collectif à Aix-les-Bains. Confirmation météo le matin même.',
    ),
  );
}

void exerciseDetails(
  Event event, {
  Future<void> Function(WidgetTester)? prepare,
  String? previewImage,
}) {
  for (final (width, scale, mode, joined) in [
    (411.0, 1.0, ThemeMode.dark, true),
    (360.0, 1.0, ThemeMode.light, true),
    (320.0, 1.6, ThemeMode.dark, true),
    (320.0, 2.0, ThemeMode.light, false),
    (600.0, 1.0, ThemeMode.dark, false),
  ]) {
    testWidgets('Fiche ${mode.name} ${width}px texte ×$scale', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 920);
      addTearDown(tester.view.reset);
      await prepare?.call(tester);
      final people = List.generate(
        4,
        (i) => EventParticipation(
          user: MinimalUser.empty().copyWith(id: i + 1),
          isImagesPublic: false,
          role: EventRole.member,
          joinedDateTime: event.startDate.subtract(const Duration(days: 12)),
          journey: null,
        ),
      );
      final details = EventDetails.empty().copyWith(
        event: event,
        currentStepId: 31,
        journeySteps: [
          EventJourneyStep(
            id: 31,
            journeyId: 17,
            name: 'Au fil du Bourget',
            position: 1,
            isCurrent: true,
            journey: MinimalJourney(
              id: 17,
              file: null,
              start: null,
              end: null,
              destination: null,
              totalDistance: 28000,
              minElevation: 230,
              maxElevation: 603,
              totalElevationGain: 450,
              totalElevationLoss: 450,
              previewImage: previewImage,
            ),
          ),
        ],
        previewParticipants: people,
        previewParticipantsCount: 9,
        callerParticipation: joined
            ? people.first.toEventCallerParticipation()
            : null,
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          darkTheme: HollyTheme.dark,
          themeMode: mode,
          home: MultiBlocProvider(
            providers: [
              RepositoryProvider<JourneyRepository>.value(value: _Journeys()),
              RepositoryProvider<EventRepository>.value(value: _Events()),
              BlocProvider<EventDetailsBloc>.value(value: _Details(details)),
              BlocProvider<MyPositionBloc>.value(value: _Position()),
            ],
            child: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 920),
                viewPadding: const EdgeInsets.only(top: 42, bottom: 24),
                padding: const EdgeInsets.only(top: 42, bottom: 24),
                textScaler: TextScaler.linear(scale),
              ),
              child: RepaintBoundary(
                key: key,
                child: EventDetailsScreen(
                  event: event.toMinimalEvent(),
                  animate: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      final action = tester.getRect(find.byType(EventJoinButton));
      final preview = tester.getRect(find.byType(EventParticipationsPreview));
      final card = tester.getRect(find.byType(EventDetailsStatusBadge));
      final tabs = tester.getRect(find.byType(GlassTabBar));
      expect(action.right, card.right);
      expect(preview.left, card.left);
      expect(card.left, 16);
      expect(card.top - tabs.bottom, greaterThanOrEqualTo(8));
      if (scale == 1) {
        expect(action.center.dy, preview.center.dy);
        expect(action.left - preview.right, 12);
      } else {
        expect(action.top - preview.bottom, 12);
      }
      expect(find.byIcon(Icons.explore_rounded).hitTestable(), findsOneWidget);
      await capture(tester, key, 'details-${mode.name}-${width.round()}');
    });
  }
}
