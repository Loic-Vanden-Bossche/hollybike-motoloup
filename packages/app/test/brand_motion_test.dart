import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/shared/routes/loading_route.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/theme/widgets/holly_mark.dart';
import 'package:hollybike/theme/widgets/ride_trail.dart';
import 'package:hollybike/ui/widgets/buttons/glass_fab.dart';
import 'package:material_ui/material_ui.dart';

Widget _artwork({bool reduced = false}) => MaterialApp(
  theme: HollyTheme.dark,
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: const Scaffold(
      body: Column(
        children: [
          HollyBrand(),
          SizedBox(width: 256, height: 90, child: RideTrail()),
        ],
      ),
    ),
  ),
);

CustomPainter _painter(WidgetTester tester, Type type) => tester
    .widget<CustomPaint>(
      find.descendant(
        of: find.byType(type),
        matching: find.byType(CustomPaint),
      ),
    )
    .painter!;

double _progress(WidgetTester tester) =>
    (_painter(tester, HollyMark) as HollyMarkPainter).progress;

void main() {
  testWidgets('Le chargement est centré et reste accessible en paysage', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 640));
    await tester.pumpWidget(
      MaterialApp(theme: HollyTheme.dark, home: const LoadingRoute()),
    );
    final screen = tester.getRect(find.byType(Scaffold));
    expect(tester.getRect(find.byType(RideBackdrop)), screen);
    expect(tester.getCenter(find.byType(HollyBrand)).dx, screen.center.dx);
    expect(
      tester.getRect(find.byType(RideTrail)).contains(screen.center),
      isTrue,
    );
    await tester.binding.setSurfaceSize(const Size(640, 156));
    await tester.pump();
    await tester.ensureVisible(find.byType(LinearProgressIndicator));
    await tester.pump();
    expect(
      tester.getBottomLeft(find.byType(LinearProgressIndicator)).dy,
      lessThanOrEqualTo(156),
    );
  });

  testWidgets('Le logo et le tracé se dessinent une seule fois', (
    tester,
  ) async {
    await tester.pumpWidget(_artwork());
    expect(find.bySemanticsLabel('HollyBike'), findsOneWidget);
    expect(_progress(tester), 0);
    final start = _painter(tester, RideTrail);
    await tester.pump(const Duration(milliseconds: 600));
    expect(_progress(tester), inExclusiveRange(0, 1));
    final middle = _painter(tester, RideTrail);
    expect(middle.shouldRepaint(start), isTrue);
    await tester.pump(const Duration(milliseconds: 700));
    expect(_progress(tester), 1);
    expect(_painter(tester, RideTrail).shouldRepaint(middle), isTrue);
    await tester.pumpWidget(_artwork());
    expect(_progress(tester), 1);
    expect(await tester.pumpAndSettle(), 1);
  });

  testWidgets('Mouvement réduit — état final dès la première image', (
    tester,
  ) async {
    await tester.pumpWidget(_artwork(reduced: true));
    expect(_progress(tester), 1);
    final trail = _painter(tester, RideTrail);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_painter(tester, RideTrail).shouldRepaint(trail), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  test('Le relief des actions cuivrées suit les états Material', () {
    for (final theme in [HollyTheme.light, HollyTheme.dark]) {
      for (final style in [
        theme.filledButtonTheme.style!,
        theme.elevatedButtonTheme.style!,
      ]) {
        final elevation = style.elevation!;
        final rest = elevation.resolve({})!;
        expect(rest, greaterThan(0));
        expect(elevation.resolve({WidgetState.pressed}), lessThan(rest));
        expect(elevation.resolve({WidgetState.focused}), greaterThan(rest));
        expect(elevation.resolve({WidgetState.disabled}), 0);
      }
    }
  });

  testWidgets('Ajouter s’enfonce puis reprend son relief au relâchement', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: Scaffold(
          floatingActionButton: GlassFab(
            onPressed: () => taps++,
            icon: Icons.add_rounded,
            label: 'Ajouter',
          ),
        ),
      ),
    );
    final fab = find.byType(GlassFab);
    double shadow() {
      final box = tester.widget<AnimatedContainer>(
        find.descendant(of: fab, matching: find.byType(AnimatedContainer)),
      );
      return (box.decoration! as ShapeDecoration).shadows!.first.blurRadius;
    }

    final rest = shadow();
    final gesture = await tester.startGesture(tester.getCenter(fab));
    await tester.pumpAndSettle();
    expect(shadow(), lessThan(rest));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(shadow(), rest);
    expect(taps, 1);
  });
}
