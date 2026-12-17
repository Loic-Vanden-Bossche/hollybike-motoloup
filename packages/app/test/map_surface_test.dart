import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/ui/widgets/map_surface.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('La carte attend son onglet et reste montée pendant le retour', (
    tester,
  ) async {
    final animation = AnimationController(vsync: tester, upperBound: 3);
    addTearDown(animation.dispose);
    Widget surface(bool loading) => MaterialApp(
      home: MapSurface(
        transition: animation,
        target: 3,
        loading: loading,
        child: const Text('Carte'),
      ),
    );
    await tester.pumpWidget(surface(true));
    animation.value = 2.8;
    await tester.pump();
    expect(find.text('Carte'), findsNothing);
    animation.value = 3;
    await tester.pump();
    final initial = tester.element(find.text('Carte'));
    await tester.pumpWidget(surface(false));
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    animation.value = 1.5;
    await tester.pump();
    expect(tester.element(find.text('Carte')), same(initial));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(surface(true));
    await tester.pumpWidget(const SizedBox.shrink());
    animation.value = 3;
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Un retour immédiat annule la création de la vue native', (
    tester,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: nav, home: const Text('Départ')),
    );
    var created = false;
    nav.currentState!.push(
      PageRouteBuilder<void>(
        transitionsBuilder: mapTransition,
        pageBuilder: (context, animation, _) => MapSurface(
          transition: animation,
          loading: true,
          child: Builder(
            builder: (_) {
              created = true;
              return const Text('Carte');
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(created, isFalse);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(created, isFalse);
    expect(find.text('Départ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La carte apparaît à la fin de la transition réelle de la page', (
    tester,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: nav, home: const Text('Départ')),
    );
    nav.currentState!.push(
      PageRouteBuilder<void>(
        transitionsBuilder: mapTransition,
        pageBuilder: (context, animation, _) => MapSurface(
          transition: animation,
          loading: false,
          child: const Text('Carte'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Carte'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Carte'), findsOneWidget);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('Départ'), findsOneWidget);
  });
}
