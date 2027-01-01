import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/group/board_page.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/offline/group_plan_store.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/offline_page.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'outing_board_test.dart' show boardData, display, tap;
import 'roll_call_test.dart' show NoGps;

class _Api extends Fake implements OutingBoardApi {
  @override
  SessionKey get session =>
      (host: 'club.example', deviceId: 'phone', email: 'alex@example.org');
  @override
  int get event => 2;
}

GroupPlan summary(String state, [int version = 4]) => GroupPlan.fromJson({
  'step': 42,
  'version': version,
  'state': state,
  'meeting': 'Parking du belvédère',
});

OutingBoard board(String state, {int self = 1, bool confirmed = false}) =>
    OutingBoard.fromJson({
      ...boardData(self: self),
      'steps': [
        {'id': 42, 'name': 'La Grave – Valloire'},
      ],
      'plans': [
        {
          'step': 42,
          'version': 4,
          'state': state,
          'meeting': 'Parking du belvédère',
          'extraSeconds': 420,
          'extraMeters': 3240,
          'pauses': 2,
          'confirmed': [1, 3, if (confirmed) 2],
        },
      ],
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  setUp(() {
    final old = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = NoGps();
    addTearDown(() => GeolocatorPlatform.instance = old);
  });

  test('a prepared download is gated until publication and removed when stale or withdrawn', () async {
    final root = await Directory.systemTemp.createTemp('hollybike-group-plans');
    addTearDown(() => root.delete(recursive: true));
    final store = GroupPlanStore(root);
    const raw = '{"points":[[6,45,0],[6.1,45,7830]]}';
    await store.save(1, summary('prepared'), 'Belvédère', raw);
    final copy = (await store.list()).single;
    expect((await copy.details()).title, 'Belvédère');
    expect(await copy.file.readAsString(), isNot(contains('confirmed')));
    await expectLater(copy.track(), throwsFormatException);
    await store.reconcile(1, [summary('published')]);
    expect(await (await store.list()).single.track(), raw);
    await store.reconcile(1, [summary('prepared', 5)]);
    expect(await store.list(), isEmpty);
    await store.save(1, summary('published', 5), 'Belvédère', raw);
    await store.save(2, summary('published', 5), 'Montagne', raw);
    await store.reconcile(1, [summary('withdrawn', 6)]);
    expect((await store.list()).single.event, 2);
    await store.reconcile(2, []);
    expect(await store.list(), isEmpty);
  });

  testWidgets(
    'a downloaded variant is accessible independently of the original pack',
    (t) async {
      final root = Directory.systemTemp.createTempSync('hollybike-standalone');
      addTearDown(() => root.delete(recursive: true));
      final library =
          OfflineLibrary(
              directory: () async => root,
              api: (_, [data]) =>
                  throw StateError('unexpected network request'),
              live: () async => false,
            )
            ..root = root
            ..ready = true;
      addTearDown(library.dispose);
      await t.runAsync(
        () => GroupPlanStore(root).save(
          1,
          summary('published'),
          'La Grave – Valloire',
          '{"points":[[6,45,0],[6.1,45,7830]]}',
        ),
      );
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: HollyTheme.dark,
            home: DownloadsPage(library: library),
          ),
        ),
      );
      for (
        var i = 0;
        i < 30 && find.text('Guider hors connexion').evaluate().isEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await t.pump();
      }
      expect(find.text('Guider hors connexion'), findsOneWidget);
      expect(find.textContaining('Aucune confirmation'), findsOneWidget);
      await t.pumpAndSettle();
      await capture(t, key, 'plan-hors-connexion');
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'publication and withdrawal are explicit organizer actions at rest',
    (t) async {
      BoardData? sent;
      final key = await display(
        t,
        ([change]) async {
          sent = change;
          return board(switch (change?['action']) {
            'publishPlan' => 'published',
            'withdrawPlan' => 'withdrawn',
            _ => 'prepared',
          });
        },
        tool: BoardTool.plans,
        planApi: _Api(),
      );
      expect(find.text('Guider sur le plan B'), findsNothing);
      expect(find.text('Télécharger le plan B'), findsOneWidget);
      await capture(t, key, 'plan-publier');
      await tap(t, 'Publier la version 4');
      expect(sent, isNull);
      await tap(t, 'Je suis à l’arrêt');
      expect(sent, {'action': 'publishPlan', 'step': 42, 'version': 4});
      await tap(t, 'Retirer la version 4');
      await tap(t, 'Je suis à l’arrêt');
      expect(sent, {'action': 'withdrawPlan', 'step': 42, 'version': 4});
      expect(find.text('Télécharger le plan B'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a member chooses a version before guidance and sees missing responses',
    (t) async {
      BoardData? sent;
      final key = await display(
        t,
        ([change]) async {
          sent = change;
          return board('published', self: 2, confirmed: change != null);
        },
        tool: BoardTool.plans,
        planApi: _Api(),
      );
      expect(find.text('Guider sur le plan B'), findsNothing);
      expect(find.text('Retirer la version 4'), findsNothing);
      expect(find.text('Rendez-vous'), findsOneWidget);
      expect(find.text('En attente · Axel, Yann'), findsOneWidget);
      await capture(t, key, 'plan-confirmer');
      await tap(t, 'Confirmer la version 4');
      await tap(t, 'Je suis à l’arrêt');
      expect(sent, {'action': 'confirmPlan', 'step': 42, 'version': 4});
      expect(find.text('Guider sur le plan B'), findsOneWidget);
      await capture(t, key, 'plan-guider');
      await t.pumpWidget(const SizedBox());
    },
  );
}
