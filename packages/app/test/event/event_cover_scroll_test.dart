import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/widgets/details/event_details_header.dart';
import 'package:hollybike/shared/widgets/bar/top_bar.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_action_icon.dart';
import 'package:hollybike/shared/widgets/hud/hud.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  testWidgets(
    'La couverture est nette au repos et le flou suit le défilement dans les deux sens',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 670);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final event = MinimalEvent.empty().copyWith(
        name: 'Les lumières de Noël • Soirée du club',
        startDate: DateTime(2026, 12, 16, 19),
      );
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.runAsync(
        () => precacheImage(
          event.imageProvider,
          tester.element(find.byType(SizedBox).first),
        ),
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: HollyTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(padding: const EdgeInsets.only(top: 42)),
              child: child!,
            ),
            home: Hud(
              topFadeController: scroll,
              appBar: TopBar(
                useTitleContainer: false,
                prefix: TopBarActionIcon(
                  onPressed: () {},
                  icon: Icons.arrow_back,
                ),
              ),
              body: NestedScrollView(
                controller: scroll,
                headerSliverBuilder: (context, _) => [
                  SliverToBoxAdapter(
                    child: EventDetailsHeader(
                      event: event,
                      uniqueKey: 'cover',
                      animate: false,
                      statusBarInset: 42,
                    ),
                  ),
                ],
                body: ListView(children: const [SizedBox(height: 1100)]),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final strip = find.byElementPredicate(
        (element) =>
            element.widget is BackdropFilter &&
            element.findAncestorWidgetOfExactType<TopBarActionIcon>() == null,
      );
      expect(strip, findsNothing);
      await capture(tester, key, 'couverture-repos');
      for (final (offset, sigma) in [(30.0, 3.0), (100.0, 6.0), (15.0, 1.5)]) {
        scroll.jumpTo(offset);
        await tester.pump();
        expect(
          tester.widget<BackdropFilter>(strip).filter,
          ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        );
        if (offset == 100) await capture(tester, key, 'couverture-defilee');
      }
      scroll.jumpTo(0);
      await tester.pump();
      expect(strip, findsNothing);
      await tester.pumpWidget(
        MaterialApp(home: Hud(appBar: const SizedBox.shrink())),
      );
      expect(strip, findsOneWidget);
    },
  );
}
