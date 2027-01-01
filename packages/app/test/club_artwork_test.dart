import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/widgets/details/event_details_header.dart';
import 'package:hollybike/event/widgets/event_cover.dart';
import 'package:hollybike/event/widgets/expenses/empty_preview_expenses_card.dart';
import 'package:hollybike/event/widgets/journey/empty_journey_preview_card.dart';
import 'package:hollybike/journey/widgets/journey_tools_modal.dart';
import 'package:hollybike/shared/widgets/app_banner.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/club_animation.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  final seasons = [
    for (final m in [4, 7, 10, 12])
      MinimalEvent.empty().copyWith(
        startDate: DateTime(2026, m, 12, 9),
        name: 'Les balcons du lac',
      ),
  ];
  for (final mode in Brightness.values) {
    final theme = HollyTheme.club(
      mode,
      mode == Brightness.dark
          ? {'accent': '#c493ff', 'action': '#fa97cb'}
          : {'accent': '#246c59', 'action': '#314ba8'},
    );
    final filter = theme.colorScheme.illustrationFilter;
    testWidgets(
      'Couvertures saisonnières et images par défaut en mode ${mode.name}',
      (t) async {
        final key = GlobalKey();
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(390, 800);
        addTearDown(t.view.reset);
        Future<void> render(Widget page, [ThemeData? override]) => t.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: override ?? theme,
              themeAnimationDuration: Duration.zero,
              home: Scaffold(body: page),
            ),
          ),
        );
        await render(const SizedBox());
        final context = t.element(find.byType(Scaffold));
        await t.runAsync(() async {
          for (final asset in [
            for (final event in seasons) event.imageProvider,
            for (final tool in JourneyToolsModal.journeyTools) tool.icon,
            const AssetImage('assets/images/wallpaper.jpg'),
          ]) {
            await precacheImage(asset, context);
          }
          for (final artwork in ClubArtwork.values) {
            await AssetLottie('assets/lottie/lottie_${artwork.asset}.json')
                .load();
          }
        });
        final covers = Column(
          children: [
            for (final event in seasons)
              Expanded(
                child: EventCover(
                  event: event,
                  animate: false,
                  uniqueKey: event.startDate.toString(),
                ),
              ),
          ],
        );
        await render(covers);
        await t.pumpAndSettle();
        expect(
          t
              .widgetList<ColorFiltered>(find.byType(ColorFiltered))
              .map((w) => w.colorFilter),
          List.filled(4, filter),
        );
        await capture(t, key, 'saisons-${mode.name}');
        await render(covers, HollyTheme.light);
        await t.pumpAndSettle();
        expect(find.byType(ColorFiltered), findsNothing);

        await render(
          Column(
            children: [
              EventDetailsHeader(
                animate: false,
                event: seasons.first,
                uniqueKey: 'cover',
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: EmptyJourneyPreviewCard(event: Event.empty()),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(height: 124, child: EmptyPreviewExpensesCard()),
              ),
              const SizedBox(height: 16),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  SizedBox.square(
                    dimension: 80,
                    child: ClubAnimation(ClubArtwork.calendar),
                  ),
                  SizedBox.square(
                    dimension: 54,
                    child: ClubAnimation(ClubArtwork.success),
                  ),
                ],
              ),
              const Spacer(),
              const AppBanner(),
            ],
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 1250));
        expect(find.byType(Lottie), findsNWidgets(4));
        final images = t.widgetList<Container>(
          find.descendant(
            of: find.byType(AppBanner),
            matching: find.byType(Container),
          ),
        );
        expect(
          (images.first.decoration as BoxDecoration).image!.colorFilter,
          filter,
        );
        expect(
          find.ancestor(
            of: find.text('Les balcons du lac'),
            matching: find.byType(ColorFiltered),
          ),
          findsNothing,
        );
        expect(
          find.ancestor(
            of: find.byType(Lottie),
            matching: find.byType(ColorFiltered),
          ),
          findsNWidgets(4),
        );
        await capture(t, key, 'illustrations-${mode.name}');
        await render(
          Align(
            alignment: Alignment.bottomCenter,
            child: JourneyToolsModal(onGpxDownloaded: (_) {}),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.ancestor(
            of: find.byType(Image),
            matching: find.byType(ColorFiltered),
          ),
          findsNWidgets(4),
        );
        await capture(t, key, 'outils-${mode.name}');
      },
    );
  }

  testWidgets(
    'La réduction des animations affiche des symboles aux couleurs du club',
    (t) async {
      final theme = HollyTheme.club(Brightness.dark, {'accent': '#fa97cb'});
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Row(
              children: [
                for (final artwork in ClubArtwork.values)
                  SizedBox.square(dimension: 40, child: ClubAnimation(artwork)),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(Lottie), findsNothing);
      for (final artwork in ClubArtwork.values) {
        expect(
          t.widget<Icon>(find.byIcon(artwork.symbol)).color,
          theme.colorScheme.secondary,
        );
      }
    },
  );
}
