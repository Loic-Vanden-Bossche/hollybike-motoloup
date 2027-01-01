import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/bar/ride_tabs.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:material_ui/material_ui.dart';

import 'club_presets.dart';
import 'event/visual_helpers.dart';

void main() {
  loadVisualFonts();

  test(
    'all palettes distinguish focus and selection in the shared controls',
    () {
      for (final mode in Brightness.values) {
        for (final club in [null, ...clubPresets.keys.map(presetClub)]) {
          final theme = HollyTheme.forClub(mode, club);
          final c = theme.colorScheme;
          final fields = theme.inputDecorationTheme;
          expect(fields.filled, isTrue);
          expect(fields.focusedBorder, isA<OutlineInputBorder>());
          expect(fields.focusedBorder!.borderSide.color, c.secondary);
          expect(fields.enabledBorder!.borderSide.color, isNot(c.secondary));
          expect(theme.sliderTheme.thumbColor, c.secondary);
          expect(theme.sliderTheme.activeTrackColor, c.secondary);
          expect(theme.textSelectionTheme.cursorColor, c.secondary);
        }
      }
    },
  );

  testWidgets('long lists retain search when the keyboard opens', (t) async {
    t.view.physicalSize = const Size(320, 570);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <int?>[];
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        home: Scaffold(
          body: Center(
            child: RideChoiceField<int?>(
              label: 'Vélo',
              value: 0,
              options: {
                null: 'Aucun vélo associé',
                for (var i = 0; i < 20; i++) i: 'Équipage $i',
              },
              onChanged: calls.add,
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Équipage 0'));
    await t.pumpAndSettle();
    final search = find.byType(TextField);
    await t.enterText(search, 'equipage 16');
    t.view.viewInsets = const FakeViewPadding(bottom: 308);
    await t.pumpAndSettle();
    expect(find.text('equipage 16'), findsOneWidget);
    expect(find.text('Équipage 16'), findsOneWidget);
    expect(find.text('Équipage 15'), findsNothing);
    await t.enterText(search, 'introuvable');
    await t.pumpAndSettle();
    expect(find.text('Aucun résultat'), findsOneWidget);
    await t.tap(find.byTooltip('Fermer'));
    await t.pumpAndSettle();
    expect(calls, isEmpty);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await t.tap(find.text('Équipage 0'));
    await t.pumpAndSettle();
    await t.tap(find.text('Aucun vélo associé'));
    await t.pumpAndSettle();
    expect(calls, [null]);
  });

  testWidgets('a disabled selector cannot be opened', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: const Scaffold(
          body: RideChoiceField<int>(
            label: 'Choix',
            value: 1,
            options: {1: 'A', 2: 'B'},
            onChanged: null,
          ),
        ),
      ),
    );
    await t.tap(find.text('A'));
    await t.pumpAndSettle();
    expect(find.text('B'), findsNothing);
  });

  testWidgets('the active page survives a change of available tabs', (t) async {
    var current = 'Récit';
    var labels = ['Séances', 'Défis', 'Récit'];
    late StateSetter update;
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, refresh) {
              update = refresh;
              return RideTabs(
                labels: labels,
                current: current,
                onChanged: (v) => refresh(() => current = v),
              );
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    int index() => t.widget<TabBar>(find.byType(TabBar)).controller!.index;
    expect(index(), 2);
    update(() => labels = ['Récit', 'Séances']);
    await t.pumpAndSettle();
    expect(index(), 0);
    await t.tap(find.text('Séances'));
    await t.pumpAndSettle();
    expect(current, 'Séances');
    expect(index(), 1);
    update(() => current = 'Récit');
    await t.pumpAndSettle();
    expect(index(), 0);
  });
}
