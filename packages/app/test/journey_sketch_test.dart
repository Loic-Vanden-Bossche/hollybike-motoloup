import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/user_journey/screens/user_journey_map/journey_sketch.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
