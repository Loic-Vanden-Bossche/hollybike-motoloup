import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/event/widgets/add_event_button.dart';
import 'package:hollybike/theme/club_finish.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/theme/widgets/club_button_painter.dart';
import 'package:hollybike/ui/widgets/buttons/glass_fab.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

Association _club(ClubEffect effect, int intensity) => Association(
  id: 8,
  name: 'Les virées',
  status: 'Enabled',
  effect: effect,
  effectIntensity: intensity,
);

void main() {
  loadVisualFonts();

  for (final mode in Brightness.values) {
    testWidgets(
      'Les huit effets réagissent une fois à chaque appui en mode ${mode.name}',
      (tester) async {
        final key = GlobalKey();
        var actions = 0;
        Future<void> render(
          ClubEffect effect,
          int intensity, {
          bool reduced = false,
        }) async {
          await tester.pumpWidget(
            MaterialApp(
              themeAnimationDuration: Duration.zero,
              theme: HollyTheme.forClub(mode, _club(effect, intensity)),
              home: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: Scaffold(
                  body: Center(
                    child: RepaintBoundary(
                      key: key,
                      child: SizedBox(
                        width: 336,
                        child: FilledButton(
                          onPressed: () => actions++,
                          child: const Text('Voir la sortie'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        Future<Uint8List?> pixels() => tester.runAsync(() async {
          final layer =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await layer.toImage();
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          image.dispose();
          return data!.buffer.asUint8List();
        });

        ClubButtonPainter painter() => tester
            .widgetList<CustomPaint>(
              find.descendant(
                of: find.byKey(key),
                matching: find.byType(CustomPaint),
              ),
            )
            .map((p) => p.painter)
            .whereType<ClubButtonPainter>()
            .single;

        final signatures = <int>{};
        for (final effect in ClubEffect.values.skip(1)) {
          await render(effect, 100);
          final initial = (await pixels())!;
          signatures.add(Object.hashAll(initial));
          expect(painter().effect, effect);
          final clock = painter().progress;
          expect(clock.isAnimating, isFalse);
          await tester.tap(find.text('Voir la sortie'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 275));
          expect(clock.isAnimating, isTrue);
          expect(clock.value, inExclusiveRange(0, 1));
          await tester.pumpAndSettle();
          expect(clock.isAnimating, isFalse);
          expect(await pixels(), orderedEquals(initial));
          await render(effect, 35, reduced: true);
          expect(painter().intensity, .35);
          expect(await pixels(), isNot(orderedEquals(initial)));
          await tester.tap(find.text('Voir la sortie'));
          await tester.pump();
          expect(painter().progress.isAnimating, isFalse);
        }
        expect(signatures, hasLength(8));
        expect(actions, 16);
        await render(ClubEffect.chrome, 0);
        expect(find.byType(ClubButtonSurface), findsNothing);
        final zero = await pixels();
        await render(ClubEffect.none, 100);
        expect(await pixels(), orderedEquals(zero!));
      },
    );
  }

  testWidgets('Les huit motifs utilisent la couleur de bouton du club', (
    tester,
  ) async {
    final key = GlobalKey();
    for (final effect in ClubEffect.values.skip(1)) {
      final theme = HollyTheme.club(Brightness.dark, {
        'accent': '#91e880',
        'action': '#ff6996',
      }, finish: ClubFinish(effect, 1));
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: 336,
                  child: ElevatedButton(
                    onPressed: () {},
                    child: const Text('Voir la sortie'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final label = tester.element(find.text('Voir la sortie'));
      expect(
        DefaultTextStyle.of(label).style.color,
        theme.colorScheme.onCopper,
      );
      await tester.runAsync(() async {
        final layer =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await layer.toImage();
        final pixels = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        // Inspect both decorative edges and the protected center above the label.
        for (final x in [12, 38, 168, 300, 324]) {
          final i = 4 * (10 * image.width + x);
          expect(
            pixels.getUint8(i),
            greaterThan(pixels.getUint8(i + 2)),
            reason: effect.name,
          );
          expect(
            pixels.getUint8(i + 2),
            greaterThan(pixels.getUint8(i + 1)),
            reason: effect.name,
          );
        }
        image.dispose();
      });
    }
  });

  testWidgets(
    'Les actions secondaires désactivées gardent leur apparence Material',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.forClub(
            Brightness.light,
            _club(ClubEffect.chrome, 100),
          ),
          home: Scaffold(
            body: Stack(
              children: [
                const Positioned.fill(child: RideBackdrop()),
                Column(
                  children: [
                    const AddEventButton(),
                    const FilledButton(
                      onPressed: null,
                      child: Text('Indisponible'),
                    ),
                    ElevatedButton(
                      onPressed: () {},
                      child: const Text('Envoyer'),
                    ),
                    GlassFab(
                      onPressed: () {},
                      icon: Icons.send,
                      label: 'Publier',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(ClubButtonSurface), findsNWidgets(3));
      expect(
        find.ancestor(
          of: find.text('Indisponible'),
          matching: find.byType(ClubButtonSurface),
        ),
        findsNothing,
      );
      final label = tester.element(find.text('Envoyer'));
      expect(
        DefaultTextStyle.of(label).style.color,
        Theme.of(label).colorScheme.onCopper,
      );
    },
  );
}
