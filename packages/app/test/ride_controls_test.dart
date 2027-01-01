import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/bar/ride_tabs.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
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
          final sections = theme.expansionTileTheme;
          expect(sections.collapsedTextColor, c.onPrimary);
          expect(sections.collapsedIconColor, c.onPrimaryContainer);
          expect(sections.textColor, c.secondary);
          expect(sections.iconColor, c.secondary);
        }
      }
    },
  );

  testWidgets('section headers and switches remain usable at double text size', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final theme = HollyTheme.forClub(Brightness.light, presetClub('glacier'));
    var changes = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Aides de navigation'),
                children: [
                  StatefulBuilder(
                    builder: (_, rebuild) => RideSwitch(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Recalcul local automatique'),
                      subtitle: const Text(
                        'Chercher sur ce téléphone une liaison vers le tracé.',
                      ),
                      value: changes.isOdd,
                      onChanged: changes >= 2
                          ? null
                          : (value) => rebuild(() => changes++),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    const header = 'Aides de navigation';
    await t.tap(find.text(header));
    await t.pumpAndSettle();
    expect(
      DefaultTextStyle.of(t.element(find.text(header))).style.color,
      theme.colorScheme.secondary,
    );
    final info = find.textContaining('Chercher sur ce téléphone');
    expect(t.getSize(info).width, greaterThan(270));
    await t.tap(info);
    await t.pumpAndSettle();
    expect(t.widget<Switch>(find.byType(Switch)).value, isTrue);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(info);
    await t.pumpAndSettle();
    expect(changes, 2);
    expect(t.takeException(), isNull);
  });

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

  const menu = 'Toutes les rubriques';
  const sections = [
    'Calendrier',
    'Activités',
    'Mes ascensions',
    'Matériel',
    'Composants',
    'Consommation',
    'Club',
  ];

  testWidgets(
    'a hidden season section is accessible with the keyboard or by scrolling',
    (t) async {
      t.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final key = GlobalKey();
      var current = sections.first;
      var labels = sections;
      late StateSetter update;
      final changes = <String>[];
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          builder: (_, child) => RepaintBoundary(key: key, child: child),
          home: Scaffold(
            appBar: AppBar(title: const Text('Ma saison')),
            body: StatefulBuilder(
              builder: (_, refresh) {
                update = refresh;
                return RideTabs(
                  labels: labels,
                  current: current,
                  onChanged: (value) => refresh(() {
                    changes.add(value);
                    current = value;
                  }),
                );
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final list = find.byTooltip(menu);
      expect(list.hitTestable(), findsOneWidget);
      expect(
        t
            .getRect(
              find.widgetWithIcon(
                IconButton,
                Icons.format_list_bulleted_rounded,
              ),
            )
            .shortestSide,
        greaterThanOrEqualTo(48),
      );
      await t.drag(find.byType(TabBar), const Offset(-250, 0));
      await t.pumpAndSettle();
      expect(find.text('Composants').hitTestable(), findsOneWidget);
      expect(list.hitTestable(), findsOneWidget);
      await t.tap(list);
      await t.pumpAndSettle();
      expect(find.byType(RideSheetOption), findsNWidgets(7));
      expect(
        t.widget<RideSheetOption>(find.byType(RideSheetOption).first).selected,
        isTrue,
      );
      await capture(t, key, 'rubriques');
      // A selected row closes the sheet without reloading the active page.
      await t.tap(find.widgetWithText(RideSheetOption, 'Calendrier'));
      await t.pumpAndSettle();
      expect(changes, isEmpty);
      expect(find.text('Calendrier').hitTestable(), findsOneWidget);

      final listButton = t.element(
        find.byIcon(Icons.format_list_bulleted_rounded),
      );
      Focus.of(listButton).requestFocus();
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(RideSheetOption, 'Club'));
      await t.pumpAndSettle();
      expect(changes, ['Club']);
      expect(find.text('Club').hitTestable(), findsOneWidget);

      await t.tap(list);
      await t.pumpAndSettle();
      update(() => labels = const ['Club', 'Calendrier']);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(RideSheetOption, 'Matériel'));
      await t.pumpAndSettle();
      expect(changes, ['Club']);
      expect(list, findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'three club tabs use the section list only when labels no longer fit',
    (t) async {
      t.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var current = 'Séances du club';
      final key = GlobalKey();
      Future<void> render(double scale) async {
        await t.pumpWidget(
          MaterialApp(
            theme: HollyTheme.forClub(Brightness.light, presetClub('grenat')),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: RepaintBoundary(key: key, child: child),
            ),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (_, update) => RideTabs(
                  labels: const ['Séances du club', 'Défis', 'Récit de saison'],
                  icons: const [
                    Icons.groups_rounded,
                    Icons.emoji_events_outlined,
                    Icons.auto_stories_outlined,
                  ],
                  current: current,
                  onChanged: (value) => update(() => current = value),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await render(1);
      expect(find.byTooltip(menu), findsNothing);
      await t.tap(find.text('Défis'));
      await t.pumpAndSettle();
      expect(current, 'Défis');
      t.view.physicalSize = const Size(320, 568);
      await render(2);
      await t.tap(find.byTooltip(menu));
      await t.pumpAndSettle();
      await capture(t, key, 'rubriques-compact');
      final last = find.widgetWithText(RideSheetOption, 'Récit de saison');
      await t.ensureVisible(last);
      await t.pumpAndSettle();
      await t.tap(last);
      await t.pumpAndSettle();
      expect(current, 'Récit de saison');
      final active = t.getRect(find.text(current));
      expect(t.getRect(find.byType(TabBar)).intersect(active), active);
      await capture(t, key, 'onglets-compact');
      await render(1);
      expect(find.text(current).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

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
