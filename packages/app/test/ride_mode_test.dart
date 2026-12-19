import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/map/event_map_controls.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:material_ui/material_ui.dart';

EventDetails liveDetails() {
  final base = EventDetails.empty();
  return base.copyWith(
    event: base.event.copyWith(status: EventStatusState.now, name: 'Savoie'),
    callerParticipation: EventCallerParticipation(
      userId: 7,
      isImagesPublic: false,
      role: EventRole.member,
      joinedDateTime: DateTime(2026),
      journey: null,
      hasRecordedPositions: false,
    ),
    journeySteps: [
      for (final n in [3, 1, 2])
        EventJourneyStep(
          id: n,
          journeyId: n,
          position: n,
          name: 'Col $n',
          isCurrent: n == 2,
          journey: MinimalJourney.fromJson({
            'id': n,
            'file': 'https://test.invalid/$n',
          }),
        ),
    ],
    currentStepId: 2,
  );
}

void main() {
  test(
    'Ride requires participation, an active outing and a usable current track',
    () {
      final event = liveDetails();
      expect(
        RideStage.current(event.copyWith(callerParticipation: null)),
        isNull,
      );
      for (final state in EventStatusState.values.where(
        (e) => e != EventStatusState.now,
      )) {
        expect(
          RideStage.current(
            event.copyWith(event: event.event.copyWith(status: state)),
          ),
          isNull,
        );
      }
      expect(RideStage.current(event.copyWith(journeySteps: [])), isNull);
      expect(RideStage.current(event.copyWith(currentStepId: 999)), isNull);
      expect(
        RideStage.current(
          event.copyWith(
            journeySteps: [],
            currentJourney: MinimalJourney.fromJson({'id': 5, 'file': '  '}),
          ),
        ),
        isNull,
      );
    },
  );

  test(
    'live stage follows the organizer and never exposes a signed file to JS',
    () {
      final event = liveDetails();
      final stage = RideStage.current(event)!;
      expect(stage.title, 'Col 2');
      expect(stage.index, 2);
      expect(stage.display['more'], isTrue);
      expect(stage.display['self'], 7);
      expect(stage.display.toString(), isNot(contains('https://')));
      final last = RideStage.current(event.copyWith(currentStepId: 3))!;
      expect(last.file, 'https://test.invalid/3');
      expect(last.display['more'], isFalse);
      expect(RideStage.current(event.copyWith(currentStepId: null))!.stepId, 2);
    },
  );

  testWidgets(
    'Ride and replay remain separate on narrow screens with large text',
    (tester) async {
      int rides = 0, replays = 0;
      for (final size in [const Size(280, 470), const Size(500, 180)]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(2),
                ),
                child: SizedBox.fromSize(
                  size: size,
                  child: EventMapControls(
                    images: const [],
                    isMapFullscreen: true,
                    onRequestFullscreen: () {},
                    onSelectPhoto: (_) {},
                    onRide: () => rides++,
                    onReplay: () => replays++,
                    onToggleTheme: () {},
                    onRecenter: () {},
                    fuel: const Icon(Icons.local_gas_station_rounded),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Ride'));
        await tester.tap(find.byTooltip('Relire'));
        expect(rides, replays);
      }
      expect(rides, 2);
    },
  );
}
