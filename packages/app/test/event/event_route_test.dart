import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/widgets/journey/timeline/animated_timeline.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/weather/types/weather_condition.dart';
import 'package:hollybike/weather/types/weather_forecast_grouped.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card_content.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

const _destination = Position(
  latitude: 45.7,
  longitude: 5.9,
  altitude: 230,
  placeName: null,
  placeType: 'unknown',
  cityName: 'Aix-les-Bains',
  countryName: 'France',
  countyName: 'Savoie',
  stateName: null,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  testWidgets(
    'Consulter une autre étape ouvre sa carte sans changer celle du groupe',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 920);
      addTearDown(tester.view.reset);
      final empty = EventDetails.empty();
      int? opened;
      Future<void> render(int current) async {
        final stages = [
          for (final (number, title) in [
            'Route du lac et des belvédères de la rive ouest',
            'Col du Chat',
          ].indexed)
            EventJourneyStep(
              id: 30 + number,
              journeyId: 80 + number,
              name: title,
              position: number + 1,
              isCurrent: current == 30 + number,
              journey: MinimalJourney(
                id: 80 + number,
                file: null,
                start: null,
                end: null,
                destination: _destination,
                totalDistance: number == 0 ? 58586 : 5614,
                minElevation: null,
                maxElevation: null,
                totalElevationGain: null,
                totalElevationLoss: number == 0 ? 0 : null,
              ),
            ),
        ];
        await tester.pumpWidget(
          MaterialApp(
            theme: HollyTheme.dark,
            home: Scaffold(
              body: MediaQuery(
                data: const MediaQueryData(
                  disableAnimations: true,
                  textScaler: TextScaler.linear(1.6),
                ),
                child: SingleChildScrollView(
                  child: AnimatedTimeline(
                    steps: stages,
                    stepJourneyById: const {},
                    eventDetails: empty.copyWith(
                      event: empty.event.copyWith(status: EventStatusState.now),
                      currentStepId: current,
                      journeySteps: stages,
                    ),
                    onViewOnMap: (id) => opened = id,
                  ),
                ),
              ),
            ),
          ),
        );
      }

      await render(31);
      expect(find.text('58,6 km  ·  Savoie'), findsOneWidget);
      expect(find.text('En cours  ·  Savoie'), findsOneWidget);
      await tester.tap(find.textContaining('Route du lac'));
      await tester.pump();
      expect(find.text('Montée'), findsNothing);
      expect(find.text('0 m'), findsOneWidget);
      await tester.tap(find.text('Voir sur la carte').first);
      expect(opened, 30);
      expect(find.text('En cours  ·  Savoie'), findsOneWidget);
      await render(30);
      await tester.pump();
      expect(find.text('5,6 km  ·  Savoie'), findsOneWidget);
      expect(find.text('Voir sur la carte'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'La météo conserve une seule unité et reste lisible en grand texte',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.reset);
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: WeatherForecastPreview(
                  destination: _destination,
                  day: const DailyWeatherGrouped(
                    date: '2026-12-19',
                    maxTemperature: '12°C',
                    minTemperature: '6°C',
                    weatherCondition: WeatherCondition.rainModerate,
                    hourlyWeather: [],
                  ),
                  onTap: () => opened = true,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Max. 12°C'), findsOneWidget);
      await tester.tap(find.text('Min. 6°C'));
      expect(opened, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
