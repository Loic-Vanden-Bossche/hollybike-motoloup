import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user_journey/screens/user_journey_map/journey_sketch.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Mesures du tracé · choisir, fermer et revenir au tracé de base',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(350, 770);
      addTearDown(t.view.reset);
      final raw = jsonEncode({
        'type': 'Feature',
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            for (int i = 0; i < 100; i++) [5.8 + i / 1000, 45.6 + i / 1000],
          ],
        },
        'properties': {
          'speed': [for (int i = 0; i < 100; i++) i % 17],
          'dtSeconds': List.filled(99, 2),
        },
      });
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: Scaffold(
            body: JourneySketch(
              source: Future.value(raw),
              event: false,
              photos: const [],
              riders: const [],
              onRetry: () {},
            ),
          ),
        ),
      );
      // The local parser runs in a real isolate, outside the widget test clock.
      for (
        int i = 0;
        i < 100 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await t.pump();
      }
      await t.pumpAndSettle();
      Future<void> tap(Finder control) async {
        await t.tap(control);
        await t.pumpAndSettle();
      }

      final base = find.text('Tracé de base');
      final speed = find.text('Vitesse');
      await tap(base);
      expect(find.text('Delta temps'), findsOneWidget);
      await tap(speed);
      expect(base, findsNothing);
      await tap(speed);
      await tap(find.byTooltip('Fermer'));
      expect(speed, findsOneWidget);
      await tap(speed);
      await tap(base);
      expect(base, findsOneWidget);
      expect(speed, findsNothing);
    },
  );

  testWidgets(
    'Un événement reste visible sans fichier avec photos et positions',
    (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              height: 380,
              child: JourneySketch(
                source: Future.value(null),
                event: true,
                photos: const [
                  [5.8, 45.7],
                ],
                riders: const [
                  [5.8, 45.7],
                ],
                selection: const [5.8, 45.7],
                onRetry: () => retries++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.textContaining('Réessayer la carte'));
      expect(retries, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Une carte vide laisse une action de secours', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JourneySketch(
            source: Future.value(null),
            event: false,
            photos: const [],
            riders: const [],
            onRetry: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Carte indisponible'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsNothing);
  });
}
