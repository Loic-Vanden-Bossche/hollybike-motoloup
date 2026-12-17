import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final (width, count) in [(320.0, 4), (390.0, 3), (720.0, 4)]) {
    testWidgets('Pills share remaining space at $width', (tester) async {
      final controller = TabController(length: count, vsync: tester);
      const items = [
        GlassTabItem(icon: Icons.info, label: 'Infos'),
        GlassTabItem(icon: Icons.photo, label: 'Photos'),
        GlassTabItem(icon: Icons.add, label: 'Mes photos'),
        GlassTabItem(icon: Icons.map, label: 'Carte'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: GlassTabBar(
                  controller: controller,
                  compactIndex: width < 500 ? 0 : null,
                  margin: EdgeInsets.zero,
                  items: items.take(count).toList(),
                ),
              ),
            ),
          ),
        ),
      );
      void check() {
        final bar = tester.getRect(find.byType(TabBar));
        final tabs = tester
            .widgetList<Tooltip>(find.byType(Tooltip))
            .map((widget) => tester.getRect(find.byWidget(widget)))
            .toList();
        expect(tabs, hasLength(count));
        expect(tabs.first.left, closeTo(bar.left + 4, 0.1));
        expect(tabs.last.right, closeTo(bar.right - 4, 0.1));
        for (var i = 2; i < count; i++) {
          expect(
            tabs[i].left - tabs[i - 1].right,
            closeTo(tabs[1].left - tabs[0].right, .1),
          );
        }
      }

      check();
      await tester.tap(find.byIcon(items[count - 1].icon));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 130));
      check();
      await tester.pumpAndSettle();
      expect(controller.index, count - 1);
      check();
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }
}
