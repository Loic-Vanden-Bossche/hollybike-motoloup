import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/bar/ride_tabs.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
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
    await t.enterText(search, '16 équip');
    await t.pumpAndSettle();
    expect(find.text('Équipage 16'), findsOneWidget);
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

  testWidgets('a short landscape list scrolls past a wrapping title', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(480, 176);
    addTearDown(t.view.reset);
    final calls = <int>[];
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: RideChoiceField<int>(
              label: 'Personne qui a avancé les dépenses',
              value: 0,
              options: const {0: 'Camille', 1: 'Lou'},
              onChanged: calls.add,
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Camille'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.scrollUntilVisible(
      find.text('Lou'),
      65,
      scrollable: find.byType(Scrollable).last,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Lou'));
    await t.pumpAndSettle();
    expect(calls, [1]);
  });

  testWidgets('the popup keeps wrapped options above the keyboard', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 570);
    t.view.viewInsets = const FakeViewPadding(bottom: 270);
    addTearDown(t.view.reset);
    final calls = <int>[];
    final key = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.7)),
          child: RepaintBoundary(key: key, child: child),
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: GlassPopupMenuButton<int>(
              tooltip: 'Plus d’actions',
              onSelected: calls.add,
              itemBuilder: (_) => [
                glassPopupMenuItem(
                  value: 1,
                  label: 'Renommer',
                  icon: Icons.edit_outlined,
                ),
                glassPopupMenuItem(
                  value: 2,
                  label: 'Définir comme actuelle',
                  icon: Icons.flag_outlined,
                ),
                glassPopupMenuItem(
                  value: 3,
                  label: 'Retirer',
                  icon: Icons.delete_outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byTooltip('Plus d’actions'));
    await t.pumpAndSettle();
    await capture(t, key, 'actions-clavier');
    final last = find.text('Retirer');
    await t.ensureVisible(last);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(last).dy, lessThan(300));
    await t.tap(last);
    await t.pumpAndSettle();
    expect(calls, [3]);
  });

  testWidgets(
    'keyboard opens and dismisses a menu without choosing an action',
    (t) async {
      final calls = <int>[];
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: Scaffold(
            body: GlassPopupMenuButton<int>(
              tooltip: 'Actions',
              icon: const Icon(Icons.more_vert),
              onSelected: calls.add,
              itemBuilder: (_) => [
                glassPopupMenuItem(value: 1, label: 'Supprimer'),
              ],
            ),
          ),
        ),
      );
      expect(
        t.getSize(find.byTooltip('Actions')).shortestSide,
        greaterThanOrEqualTo(48),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(find.text('Supprimer'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.text('Supprimer'), findsNothing);
      expect(calls, isEmpty);
    },
  );

  testWidgets('a short landscape confirmation scrolls to the actions', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(480, 220);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    bool? choice;
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.forClub(Brightness.light, presetClub('grenat')),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.7)),
          child: RepaintBoundary(key: key, child: child),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                choice = await showGlassConfirmationDialog(
                  context: context,
                  title: 'Annuler la déclaration',
                  message:
                      'Cette action ne peut pas annuler un virement bancaire.',
                  confirmLabel: 'Annuler cet envoi',
                  destructiveConfirm: true,
                );
              },
              child: const Text('Détails'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Détails'));
    await t.pumpAndSettle();
    await capture(t, key, 'confirmation-paysage');
    expect(t.takeException(), isNull);
    final confirm = find.text('Annuler cet envoi');
    await t.ensureVisible(confirm);
    await t.pumpAndSettle();
    await t.tap(confirm);
    await t.pumpAndSettle();
    expect(choice, isTrue);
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
