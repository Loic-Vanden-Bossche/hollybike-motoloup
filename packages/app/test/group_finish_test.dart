import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/event/group/board_page.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'outing_board_test.dart' show boardData, display, now, tap;
import 'roll_call_test.dart' show NoGps;

final initial = now + const Duration(hours: 4).inMilliseconds;
int finish(int minutes) => initial + Duration(minutes: minutes).inMilliseconds;

OutingBoard board({
  int self = 1,
  bool live = true,
  int extra = 0,
  int consent = 0,
}) {
  final data = boardData(self: self);
  data['group']['start'] = now;
  data['group']['phase'] = live ? 'Now' : 'Scheduled';
  data['group']['finish'] = finish(extra);
  data['finish'] = finish(extra);
  data['originalFinish'] = initial;
  data['sharingUntil'] = finish(consent);
  return OutingBoard.fromJson(data);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  setUp(() {
    final old = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = NoGps();
    addTearDown(() => GeolocatorPlatform.instance = old);
  });

  testWidgets(
    'a scheduled ride shows the deadline before extensions become available',
    (t) async {
      await display(
        t,
        ([change]) async => board(live: false),
        tool: BoardTool.finish,
      );
      expect(find.text('24/08 · 12:20'), findsOneWidget);
      expect(find.textContaining('4 h'), findsOneWidget);
      expect(find.text('Ajouter 30 min'), findsNothing);
      expect(find.text('Prolonger mon autorisation GPS'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'an organizer confirms the exact new deadline independently of GPS',
    (t) async {
      BoardData? sent;
      final key = await display(t, ([change]) async {
        sent = change;
        return board(extra: change == null ? 0 : 60);
      }, tool: BoardTool.finish);
      await capture(t, key, 'fin-prolonger');
      await tap(t, 'Ajouter 60 min');
      expect(sent, isNull);
      expect(find.textContaining('24/08 · 13:20'), findsOneWidget);
      await tap(t, 'Je suis à l’arrêt');
      expect(sent, {
        'action': 'extend',
        'minutes': 60,
        'expectedFinish': initial,
      });
      expect(find.text('24/08 · 13:20'), findsOneWidget);
      expect(
        find.text('Autorisé au plus tard jusqu’au 24/08 · 12:20.'),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'personal extension is explicit and revocable after a second extension',
    (t) async {
      final actions = <BoardData>[];
      final key = await display(t, ([change]) async {
        if (change != null) actions.add(change);
        return board(
          self: 2,
          extra: actions.isEmpty ? 60 : 90,
          consent: actions.length == 1 ? 60 : 0,
        );
      }, tool: BoardTool.finish);
      expect(find.text('Ajouter 60 min'), findsNothing);
      await capture(t, key, 'fin-gps');
      await tap(t, 'Prolonger mon autorisation GPS');
      expect(actions, isEmpty);
      await tap(t, 'Autoriser');
      expect(actions.single, {
        'action': 'allowExtra',
        'value': true,
        'expectedFinish': finish(60),
      });
      expect(find.text('Prolonger mon autorisation GPS'), findsOneWidget);
      await capture(t, key, 'fin-revoquer');
      await tap(t, 'Retirer mon accord');
      await tap(t, 'Retirer mon accord');
      expect(actions.last, {
        'action': 'allowExtra',
        'value': false,
        'expectedFinish': finish(90),
      });
      expect(find.text('Retirer mon accord'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('three hours is the maximum total extension', (t) async {
    await display(
      t,
      ([change]) async => board(extra: change == null ? 150 : 180),
      tool: BoardTool.finish,
    );
    expect(find.text('Ajouter 60 min'), findsNothing);
    await tap(t, 'Ajouter 30 min');
    await tap(t, 'Je suis à l’arrêt');
    expect(find.text('Ajouter 30 min'), findsNothing);
    expect(find.textContaining('durée maximale'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
