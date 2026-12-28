import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/event/group/board_page.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'outing_board_test.dart' show display, now, tap;
import 'roll_call_test.dart' show live, NoGps, MovingGps;

class _FixedPoint extends MovingGps {
  @override
  double distanceBetween(double a, double b, double c, double d) => 0;

  void stationary(int age) => fixes.add(
    Position(
      latitude: 45.7001,
      longitude: 6.0902,
      timestamp: DateTime.now().subtract(Duration(seconds: age)),
      accuracy: 3,
      altitude: 270,
      altitudeAccuracy: 1,
      heading: 120,
      headingAccuracy: 8,
      speed: 0,
      speedAccuracy: .2,
    ),
  );
}

BoardData incidentData({
  String state = 'open',
  int self = 2,
  int lifetime = 600000,
}) {
  final data = live(self: self);
  data['incidents'] = [
    {
      'id': 42,
      'member': 1,
      'kind': 'flat',
      'pace': 'easy',
      'at': now - 90000,
      'text': 'Pneu arrière à plat, parking du belvédère.',
      'version': 3,
      'helper': state == 'open' ? null : 2,
      'state': state,
      'lat': 45.7001,
      'lon': 6.0902,
      'expires': now + lifetime,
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
    addTearDown(() => GeolocatorPlatform.instance = old);
  });

  testWidgets(
    'a recent mechanical status prefills the request, coordinates are opt-in',
    (t) async {
      final data = live();
      data['group']['members'][1]['signal'] = 'mechanical';
      data['group']['members'][1]['reported'] = now - 20000;
      BoardData? sent;
      final key = await display(t, ([change]) async {
        sent = change;
        return OutingBoard.fromJson(data);
      }, tool: BoardTool.assistance);
      await tap(t, 'Signaler un incident');
      expect(find.text('Panne mécanique'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Je suis au parking.');
      await t.pumpAndSettle();
      await capture(t, key, 'incident-signalement');
      await tap(t, 'Continuer');
      await tap(t, 'Je suis à l’arrêt');
      expect(sent, {
        'action': 'incident',
        'kind': 'mechanical',
        'text': 'Je suis au parking.',
      });
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the member previews a stationary point before explicit consent',
    (t) async {
      final gps = _FixedPoint();
      GeolocatorPlatform.instance = gps;
      addTearDown(gps.fixes.close);
      BoardData? sent;
      final key = await display(t, ([change]) async {
        sent = change;
        return OutingBoard.fromJson(live());
      }, tool: BoardTool.assistance);
      await tap(t, 'Signaler un incident');
      await t.tap(find.byType(DropdownButton<String>));
      await t.pumpAndSettle();
      await tap(t, 'Crevaison');
      await tap(t, 'Partager ma position une fois');
      await tap(t, 'Continuer');
      gps.stationary(4);
      gps.stationary(0);
      await t.pumpAndSettle();
      expect(sent, isNull);
      expect(find.textContaining('45.70010, 6.09020'), findsOneWidget);
      await capture(t, key, 'incident-point');
      await tap(t, 'Envoyer avec ce point');
      expect(sent, {
        'action': 'incident',
        'kind': 'flat',
        'lat': 45.7001,
        'lon': 6.0902,
      });
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a helper reports progress, only the reporter or manager can close',
    (t) async {
      final actions = <BoardData>[];
      final key = await display(t, ([change]) async {
        if (change != null) actions.add(change);
        return OutingBoard.fromJson(
          incidentData(
            state: ['open', 'taken', 'fixed', 'open'][actions.length],
          ),
        );
      }, tool: BoardTool.assistance);
      await capture(t, key, 'incident-aider');
      await tap(t, 'Je m’en occupe');
      await tap(t, 'Je suis à l’arrêt');
      expect(actions.single, {'action': 'take', 'id': 42, 'version': 3});
      await tap(t, 'Signaler la résolution');
      await tap(t, 'Je suis à l’arrêt');
      expect(actions.last['action'], 'fixed');
      expect(find.text('Confirmer la résolution'), findsNothing);
      await tap(t, 'Passer le relais');
      await tap(t, 'Je suis à l’arrêt');
      expect(actions.last['action'], 'release');
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'confirmed resolution hides coordinates even if the payload still contains them',
    (t) async {
      BoardData? sent;
      final key = await display(t, ([change]) async {
        sent = change;
        return OutingBoard.fromJson(
          incidentData(state: sent == null ? 'fixed' : 'closed', self: 1),
        );
      }, tool: BoardTool.assistance);
      expect(find.text('Signaler un incident'), findsNothing);
      await capture(t, key, 'incident-resolu');
      await tap(t, 'Confirmer la résolution');
      await tap(t, 'Je suis à l’arrêt');
      expect(sent, {'action': 'closeIncident', 'id': 42, 'version': 3});
      expect(find.text('Voir le point partagé'), findsNothing);
      expect(find.text('Signaler un incident'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('coordinates expire without waiting for a refresh', (t) async {
    await display(
      t,
      ([change]) async => OutingBoard.fromJson(incidentData(lifetime: 3000)),
      tool: BoardTool.assistance,
    );
    expect(find.text('Voir le point partagé'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(find.text('Voir le point partagé'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
