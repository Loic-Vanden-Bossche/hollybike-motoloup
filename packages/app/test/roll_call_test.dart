import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/event/group/board_page.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';
import 'outing_board_test.dart' show boardData, display, now, tap;

class NoGps extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;
}

class MovingGps extends GeolocatorPlatform {
  final fixes = StreamController<Position>();
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      fixes.stream;
}

BoardData live({int self = 2, bool empty = false}) {
  final data = boardData(self: self);
  data['group']['phase'] = 'Now';
  data['group']['members'][2]['pilot'] = 1;
  data['steps'] = [
    {'id': 12, 'name': 'Tour du lac'},
  ];
  data['stops'] = [
    if (!empty)
      {
        'id': 24,
        'step': 12,
        'name': 'Belvédère du mont',
        'at': now,
        'closed': false,
        'marks': [
          {'member': 1, 'state': 'here', 'version': 1},
          {'member': 3, 'state': 'here', 'version': 1},
        ],
      },
  ];
  return data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  setUp(() {
    final old = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = NoGps();
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => GeolocatorPlatform.instance = old);
  });

  testWidgets(
    'losing permission after a moving fix does not unlock manual confirmation',
    (t) async {
      final gps = MovingGps();
      GeolocatorPlatform.instance = gps;
      addTearDown(gps.fixes.close);
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SignalSheet.stopped('Confirmer le pointage')),
        ),
      );
      await t.pumpAndSettle();
      gps.fixes.add(
        Position(
          latitude: 45,
          longitude: 6,
          timestamp: DateTime.now(),
          accuracy: 5,
          speed: 12,
          speedAccuracy: .2,
          heading: 150,
          headingAccuracy: 1,
          altitude: 300,
          altitudeAccuracy: 2,
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('En mouvement'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      GeolocatorPlatform.instance = NoGps();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('Je suis à l’arrêt'), findsNothing);
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await t.pumpWidget(const SizedBox());
    },
  );

  test('sweep only checks riders from the same pace, organizer checks all', () {
    for (final (self, ids) in [
      (1, [1, 2, 3, 4]),
      (2, [1, 2, 3]),
      (3, [3]),
    ]) {
      final board = OutingBoard.fromJson(live(self: self));
      final allowed = board.group.members
          .where((m) => board.current!.canMark(board.group, m))
          .map((m) => m.id);
      expect(allowed, ids);
    }
  });

  testWidgets(
    'a local draft survives offline failure and counts only after explicit submission',
    (t) async {
      final data = live();
      final actions = <BoardData>[];
      Future<OutingBoard> request([BoardData? change]) async {
        if (change != null) {
          actions.add(change);
          if (actions.length == 1) throw Exception('offline');
          data['stops'][0]['marks'].add({
            'member': 2,
            'state': 'here',
            'version': 1,
          });
        }
        return OutingBoard.fromJson(data);
      }

      final key = await display(
        t,
        request,
        tool: BoardTool.rollCall,
        draftKey: 'example',
      );
      expect(find.text('2/4 personnes · 1/3 motos'), findsOneWidget);
      expect(find.text('2/3 personnes · 1/2 motos'), findsOneWidget);
      await tap(t, 'Axel · Vous');
      expect(find.byType(RideSheetOption), findsNWidgets(4));
      await capture(t, key, 'appel-choix');
      await tap(t, 'Présent');
      expect(actions, isEmpty);
      expect(find.text('Sur ce téléphone · Présent'), findsOneWidget);
      expect(find.text('2/4 personnes · 1/3 motos'), findsOneWidget);
      expect(find.text('Serre-file · Sans réponse'), findsNothing);
      await capture(t, key, 'appel-local');
      await tap(t, 'Envoyer le pointage');
      await tap(t, 'Je suis à l’arrêt');
      expect(actions.length, 1);
      expect(find.textContaining('Envoi non confirmé'), findsWidgets);
      await t.pumpWidget(const SizedBox());
      await display(t, request, tool: BoardTool.rollCall, draftKey: 'example');
      await t.pump(const Duration(seconds: 15));
      await t.pumpAndSettle();
      expect(actions.length, 1);
      await tap(t, 'Envoyer le pointage');
      await tap(t, 'Je suis à l’arrêt');
      expect(actions.last, {
        'action': 'mark',
        'id': 24,
        'target': 2,
        'state': 'here',
        'version': 0,
      });
      expect(actions.length, 2);
      expect(find.text('3/4 personnes · 2/3 motos'), findsOneWidget);
      expect(find.textContaining('Sur ce téléphone'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('an updated mark must be reviewed before sending', (t) async {
    final data = live();
    await display(t, ([change]) async {
      expect(change, isNull);
      return OutingBoard.fromJson(data);
    }, tool: BoardTool.rollCall);
    await tap(t, 'Axel · Vous');
    await tap(t, 'Présent');
    data['stops'][0]['marks'].add({'member': 2, 'state': 'left', 'version': 1});
    data['stops'][0]['marks'].add({'member': 4, 'state': 'meet', 'version': 1});
    await t.pump(const Duration(seconds: 12));
    await t.pumpAndSettle();
    // Both the group and the easy pace now expect just the pilot/passenger pair.
    expect(find.text('2/2 personnes · 1/1 motos'), findsNWidgets(2));
    expect(find.text('À revoir · Présent'), findsOneWidget);
    await tap(t, 'Axel · Vous');
    expect(
      find.textContaining('Réponse reçue par le club · Parti de son côté'),
      findsOneWidget,
    );
    expect(
      t
          .widget<RideSheetOption>(
            find.widgetWithText(RideSheetOption, 'Présent'),
          )
          .selected,
      isTrue,
    );
    await tap(t, 'Effacer la réponse locale');
    expect(find.text('Envoyer le pointage'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('open a new roll call without sharing a location', (t) async {
    BoardData? sent;
    final key = await display(t, ([change]) async {
      sent = change;
      return OutingBoard.fromJson(live(self: 1, empty: true));
    }, tool: BoardTool.rollCall);
    await tap(t, 'Ouvrir un appel');
    await t.enterText(find.byType(TextField), 'Belvédère du mont');
    await t.pumpAndSettle();
    await tap(t, 'Sans étape');
    await tap(t, 'Tour du lac');
    await tap(t, 'Tour du lac');
    await tap(t, 'Sans étape');
    expect(find.text('Belvédère du mont'), findsOneWidget);
    await capture(t, key, 'appel-ouvrir');
    await tap(t, 'Continuer');
    await tap(t, 'Je suis à l’arrêt');
    expect(sent, {'action': 'startStop', 'text': 'Belvédère du mont'});
    await t.pumpWidget(const SizedBox());
  });
}
