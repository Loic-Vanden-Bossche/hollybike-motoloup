import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/group/group_board.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'ride_group_test.dart' show display, fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  testWidgets('roster centers attendance and clears Android navigation', (
    tester,
  ) async {
    const height = 800.0;
    const nav = 48.0;
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(360, height)
      ..viewPadding = const FakeViewPadding(bottom: nav)
      ..padding = const FakeViewPadding(bottom: nav);
    addTearDown(tester.view.reset);
    final group = fixture(phase: 'Scheduled');
    final key = GlobalKey();
    int? selected;
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: HollyTheme.dark,
          home: Scaffold(
            body: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverOverlapAbsorber(
                  handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                    context,
                  ),
                  sliver: const SliverToBoxAdapter(child: SizedBox()),
                ),
              ],
              body: GroupBoard(
                roster: const Text('Inscrits'),
                group: group,
                now: group.now,
                positions: const {},
                onRefresh: () async {},
                onAssign: (m) => selected = m.id,
                onAttendance: (_) {},
                onSignal: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(GroupBoard), const Offset(0, -1800));
    await tester.pumpAndSettle();
    Finder line(String name) =>
        find.ancestor(of: find.text(name), matching: find.byType(InkWell));
    for (final (name, status) in [
      ('Nina', Icons.pending_outlined),
      ('Jess', Icons.access_time_rounded),
      ('Gaël', Icons.check_circle_rounded),
    ]) {
      final row = line(name);
      for (final icon in [status, Icons.chevron_right_rounded]) {
        final marker = find.descendant(of: row, matching: find.byIcon(icon));
        expect(
          tester.getCenter(marker).dy,
          closeTo(tester.getCenter(row).dy, .1),
        );
      }
    }
    final last = line('Gaël');
    expect(
      tester.getBottomLeft(last).dy,
      closeTo(height - nav - RideSpacing.section, 1),
    );
    await capture(tester, key, 'groupe-inscrits');
    await tester.tap(last);
    expect(selected, 8);
  });

  testWidgets('my pace narrows the status counts without changing attendance', (
    tester,
  ) async {
    await display(tester, fixture());
    await tester.tap(find.text('Mon rythme'));
    await tester.pumpAndSettle();
    expect(find.text('4 sur 8 membres'), findsOneWidget);
    expect(find.text('6 / 8'), findsOneWidget);
    expect(find.text('RÉGULIER'), findsNothing);
    await tester.tap(find.text('À aider'));
    await tester.pumpAndSettle();
    expect(find.text('2 sur 8 membres'), findsOneWidget);
    expect(find.textContaining('dont 1 dans mon rythme'), findsOneWidget);
    expect(find.text('Alexis'), findsOneWidget);
    expect(find.text('Gaël'), findsOneWidget);
    expect(find.text('Marine'), findsNothing);
    await tester.tap(find.text('En retard'));
    await tester.pumpAndSettle();
    expect(find.text('0 sur 8 membres'), findsOneWidget);
    await tester.tap(find.textContaining('Afficher tout le groupe'));
    await tester.pumpAndSettle();
    expect(find.text('8 membres'), findsOneWidget);
    expect(
      tester.widget<FilterChip>(find.byType(FilterChip)).selected,
      isFalse,
    );
  });

  testWidgets(
    'Même si personne de mon rythme ne demande d’aide, les autres restent accessibles',
    (t) async {
      final ride = fixture()..members.removeWhere((member) => member.id == 2);
      await display(t, ride);
      await t.tap(find.text('Mon rythme'));
      await t.pumpAndSettle();
      expect(find.textContaining('1, dont 0 dans mon rythme'), findsOneWidget);
      await t.tap(find.text('À aider'));
      await t.pumpAndSettle();
      expect(find.text('Gaël'), findsOneWidget);
      await t.tap(find.text('À aider'));
      await t.pumpAndSettle();
      expect(t.widget<FilterChip>(find.byType(FilterChip)).selected, isTrue);
      expect(find.text('Gaël'), findsNothing);
    },
  );

  testWidgets(
    'the embedded board puts my crew and active notices before the roster',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final group = fixture(self: 3);
      var refreshed = false;
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: HollyTheme.light,
            home: Scaffold(
              body: NestedScrollView(
                headerSliverBuilder: (context, _) => [
                  SliverOverlapAbsorber(
                    handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                      context,
                    ),
                    sliver: const SliverToBoxAdapter(child: SizedBox()),
                  ),
                ],
                body: GroupBoard(
                  group: group,
                  now: group.now,
                  positions: const {},
                  roster: const Text('Participants'),
                  crew: const Text('Point de regroupement'),
                  onRefresh: () async {
                    refreshed = true;
                  },
                  onAssign: (_) {},
                  onAttendance: (_) {},
                  onSignal: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsNothing);
      expect(find.text('Le groupe'), findsNothing);
      expect(find.text('Tranquille'), findsOneWidget);
      final partner = tester.getCenter(find.text('Passager avec Alexis')).dy;
      final meeting = tester.getCenter(find.text('Point de regroupement')).dy;
      expect(meeting, greaterThan(partner));
      expect(
        tester.getCenter(find.text('Participants')).dy,
        greaterThan(meeting),
      );
      await tester.tap(find.byTooltip('Actualiser le groupe'));
      expect(refreshed, isTrue);
      await tester.pumpAndSettle();
      await capture(tester, key, 'groupe-equipage');
    },
  );

  testWidgets(
    'old signals disappear from the personal action and help filter',
    (tester) async {
      final group = fixture(self: 2);
      group.members.removeWhere((m) => m.pace != 'easy');
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: Scaffold(
            body: GroupBoard(
              group: group,
              now: group.now + const Duration(minutes: 16).inMilliseconds,
              positions: const {},
              onRefresh: () async {},
              onAssign: (_) {},
              onAttendance: (_) {},
              onSignal: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.text('Mon rythme'), findsNothing);
      expect(find.text('Pilote avec Léna'), findsOneWidget);
      expect(find.text('Envoyer un statut'), findsOneWidget);
      expect(find.textContaining('Problème mécanique'), findsNothing);
      await tester.tap(find.text('À aider'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Afficher tout le groupe'), findsOneWidget);
    },
  );

  testWidgets('long crew names and a narrow draft keep the role readable', (
    tester,
  ) async {
    final group = fixture(self: 3, phase: 'Pending', longName: true);
    await display(tester, group, width: 320, scale: 2);
    expect(find.textContaining('Passager avec Alexandre'), findsOneWidget);
    expect(find.text('Signaler ma présence'), findsNothing);
    await tester.ensureVisible(find.text('Mon rythme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mon rythme'));
    await tester.pumpAndSettle();
    expect(find.text('4 sur 8 membres'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
