import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Un seul fondu par chargement, sans recréer le contenu', (
    tester,
  ) async {
    final field = GlobalKey();
    Future<void> render(
      int? revision, {
      bool reduced = false,
      bool visible = true,
    }) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: TickerMode(
          enabled: visible,
          child: ContentReveal(
            ready: revision != null,
            revision: revision,
            child: SizedBox(key: field, width: 120, height: 36),
          ),
        ),
      ),
    );
    double opacity() => tester
        .widget<FadeTransition>(find.byType(FadeTransition))
        .opacity
        .value;
    await render(null);
    final original = field.currentContext;
    expect(opacity(), 1);
    await render(1);
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 80));
    final partial = opacity();
    expect(partial, inExclusiveRange(0, 1));
    await render(1);
    expect(opacity(), partial);
    await render(2);
    expect(opacity(), partial);
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    await render(2);
    expect(opacity(), 1);
    expect(field.currentContext, same(original));
    await render(3);
    await tester.pump(const Duration(milliseconds: 50));
    expect(opacity(), inExclusiveRange(0, 1));
    await render(3, reduced: true);
    expect(opacity(), 1);
    await render(4, reduced: true);
    expect(opacity(), 1);
    await render(4, visible: false);
    await render(5, visible: false);
    expect(opacity(), 1);
    await render(5);
    expect(opacity(), 1);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
    'Le contenu grandit progressivement en gardant son bord supérieur',
    (tester) async {
      Future<void> render(bool ready) => tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Align(
            alignment: Alignment.topCenter,
            child: ContentReveal(
              ready: ready,
              resize: true,
              child: SizedBox(height: ready ? 140 : 20, width: 200),
            ),
          ),
        ),
      );
      final box = find.byType(AnimatedSize);
      await render(false);
      final top = tester.getTopLeft(box);
      await render(true);
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.getSize(box).height, inExclusiveRange(20, 140));
      expect(tester.getTopLeft(box), top);
      await tester.pumpAndSettle();
      expect(tester.getSize(box).height, 140);
    },
  );
}
