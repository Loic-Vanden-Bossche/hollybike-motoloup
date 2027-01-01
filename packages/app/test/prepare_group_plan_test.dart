import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/journey/conditions/detour.dart';
import 'package:hollybike/journey/conditions/prepare_group_plan.dart';
import 'package:hollybike/journey/conditions/road_check.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'outing_board_test.dart' show boardData;
import 'road_check_test.dart' as road;

void main() {
  loadVisualFonts();

  test(
    'send a navigable road without private measurements or forecast data',
    () {
      final track = planGeometry({
        'points': [
          [6, 45, 0, 'private'],
          [6.1, 45, 7830, 'private'],
        ],
        'hours': [1, 2],
        'schedule': [
          {'meters': 0, 'arrival': 0, 'departure': 0},
          {'meters': 7830, 'arrival': 660, 'departure': 660},
        ],
        'navigation': {
          'marks': [
            {'at': 50, 'road': 'D 34', 'owner': 'private'},
          ],
        },
      });
      expect(track.toString(), isNot(contains('private')));
      expect(track.containsKey('hours'), isFalse);
      expect(GuideRoute.read(track).length, 7830);
    },
  );

  testWidgets(
    'a replacement is a preparation for the selected stage and version only',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final check = road.variant(road.fixture());
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final report = RoadReport(
        check.plan,
        check.stages,
        check.alerts,
        now,
        check.forecasts,
      );
      BoardData? sent;
      Future<OutingBoard> request([BoardData? change]) async {
        sent = change;
        return OutingBoard.fromJson({
          ...boardData(),
          'steps': [
            {'id': 42, 'name': 'La Grave – Valloire'},
          ],
          'plans': [
            {
              'step': 42,
              'version': change == null ? 3 : 4,
              'state': 'prepared',
            },
          ],
        });
      }

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: HollyTheme.dark,
            home: Scaffold(
              appBar: AppBar(title: const Text('Variante proposée')),
              body: SafeArea(
                child: PrepareGroupPlan(
                  step: 42,
                  result: Detour(report, 420, 3240, road.line, now),
                  request: request,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Préparer le plan B du groupe'));
      await tester.pumpAndSettle();
      expect(find.textContaining('annulera ses confirmations'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '    ');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Préparer'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
      expect(sent, isNull);
      await tester.tap(find.text('Préparer le plan B du groupe'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'Parking du belvédère',
      );
      await tester.pumpAndSettle();
      await capture(tester, key, 'plan-preparer');
      tester.view.physicalSize = const Size(320, 640);
      tester.view.viewInsets = const FakeViewPadding(bottom: 230);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text('Préparer')).dy, lessThan(410));
      await tester.tap(find.text('Préparer'));
      await tester.pumpAndSettle();
      expect(sent!['action'], 'preparePlan');
      expect(sent!['step'], 42);
      expect(sent!['meeting'], 'Parking du belvédère');
      expect(sent!['version'], 3);
      expect(sent!['extraSeconds'], 420);
      expect(find.textContaining('version 4'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
