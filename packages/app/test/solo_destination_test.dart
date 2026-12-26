import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/solo/solo_destination.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const start = [5.91, 45.55];
  const here = [5.95, 45.55];
  late StreamController<Position> gps;
  late DateTime time;
  SoloPlan? result;
  final requests = <Map<String, dynamic>>[];
  setUp(() {
    gps = StreamController<Position>.broadcast(sync: true);
    result = null;
    requests.clear();
  });
  tearDown(() async {
    if (!gps.isClosed) await gps.close();
  });

  void fix(int offset, {double speed = 0, double accuracy = 4}) {
    gps.add(
      Position(
        longitude: here[0],
        latitude: here[1],
        timestamp: time.add(Duration(seconds: offset)),
        altitude: 310,
        accuracy: accuracy,
        altitudeAccuracy: 1,
        heading: 1,
        headingAccuracy: 1,
        speed: speed,
        speedAccuracy: 1,
      ),
    );
  }

  Map<String, dynamic> leg() => {
    'shape': [here, start],
    'meters': 3500,
    'seconds': 480,
  };
  Future<void> open(
    WidgetTester tester, {
    Completer<Map<String, dynamic>>? pending,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              child: const Text('Guider'),
              onPressed: () async {
                result = await showModalBottomSheet<SoloPlan>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => RideDestinationSheet(
                    fixes: gps.stream,
                    start: start,
                    route: (request) {
                      requests.add(request);
                      return pending?.future ?? Future.value(leg());
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Guider'));
    await tester.pumpAndSettle();
    time = DateTime.now();
  }

  testWidgets(
    'a temporary return uses the latest stationary fix and the original start',
    (tester) async {
      await open(tester);
      final back = find.text('Retour au départ');
      await tester.tap(back);
      expect(requests, isEmpty);
      fix(-4);
      fix(-1);
      await tester.pump();
      expect(requests, isEmpty);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(requests.single['start'], here);
      expect(requests.single['end'], start);
      expect(result?.mode, SoloMode.destination);
      expect(result?.path, [here, start]);
      expect(gps.hasListener, isFalse);
      expect(gps.isClosed, isFalse);
    },
  );

  testWidgets('a destination chosen at a stop respects the riding profile', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Sinueux'));
    expect(requests, isEmpty);
    fix(-4);
    fix(-1);
    await tester.pump();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Rapide'))
          .selected,
      isTrue,
    );
    for (final option in ['Sinueux', 'Sans péage', 'Sans autoroute']) {
      await tester.tap(find.text(option));
      await tester.pump();
    }
    expect(requests, isEmpty);
    await tester.tap(find.text('Retour au départ'));
    await tester.pumpAndSettle();
    final leg = requests.single;
    expect(leg['profile'], 'winding');
    expect(leg['avoidTolls'], isTrue);
    expect(leg['avoidHighways'], isTrue);
    expect(result?.options.winding, isTrue);
  });

  testWidgets(
    'moving, unavailable and stale GPS disable routing even with a late reply',
    (tester) async {
      final pending = Completer<Map<String, dynamic>>();
      await open(tester, pending: pending);
      fix(-5);
      fix(-2);
      await tester.pump();
      await tester.tap(find.text('Retour au départ'));
      await tester.pump();
      expect(requests, hasLength(1));
      fix(-1, speed: 9);
      pending.complete(leg());
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(find.textContaining('Arrêtez-vous'), findsOneWidget);
      fix(0, accuracy: 80);
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      time = DateTime.now();
      fix(-4);
      fix(-1);
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      time = DateTime.now();
      fix(-4);
      fix(-1);
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
      await tester.pump(const Duration(seconds: 7));
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      await gps.close();
      await tester.pump();
      expect(find.textContaining('GPS interrompu'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));
      expect(result, isNull);
    },
  );

  testWidgets(
    'the IGN search sends only an explicit query and returns the selected place',
    (tester) async {
      final lookups = <Uri>[];
      final client = MockClient((req) async {
        lookups.add(req.url);
        return http.Response('''{"features":[
        {"properties":{"name":"Lac"},"geometry":{"coordinates":[5.91,45.55]}},
        {"properties":{"name":"Invalide"},"geometry":{"coordinates":[999,222]}}
      ]}''', 200);
      });
      (String, Point)? place;
      await http.runWithClient(
        () => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SoloPlaceSearch(enabled: true, onSelect: (p) => place = p),
            ),
          ),
        ),
        () => client,
      );
      await tester.enterText(find.byType(TextField), 'Lac');
      expect(lookups, isEmpty);
      await tester.tap(find.byTooltip('Rechercher'));
      await tester.pumpAndSettle();
      expect(lookups.single.host, 'data.geopf.fr');
      expect(lookups.single.queryParameters, {
        'q': 'Lac',
        'index': 'address,poi',
        'limit': '6',
      });
      expect(find.text('Invalide'), findsNothing);
      expect(place, isNull);
      await tester.tap(find.byType(ListTile));
      expect(place?.$1, 'Lac');
      expect(place?.$2, start);
    },
  );

  testWidgets(
    'personal planning uses the same search only in destination mode',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 870);
      addTearDown(tester.view.reset);
      final library = OfflineLibrary(
        api: (_, [data]) => throw StateError('Unexpected API'),
        live: () async => false,
        directory: () => throw StateError('Unexpected disk access'),
      );
      addTearDown(library.dispose);
      await tester.pumpWidget(
        MaterialApp(home: SoloPage(library: library, owner: 7)),
      );
      expect(find.byType(SoloPlaceSearch), findsNothing);
      await tester.tap(find.text('Destination'));
      await tester.pumpAndSettle();
      expect(find.byType(SoloPlaceSearch), findsOneWidget);
      for (final option in [
        'Rapide',
        'Sinueux',
        'Sans péage',
        'Sans autoroute',
      ]) {
        expect(find.text(option), findsOneWidget);
      }
      await tester.enterText(find.byType(TextField), 'Le');
      await tester.tap(find.byTooltip('Rechercher'));
      await tester.pumpAndSettle();
      expect(find.text('Saisissez au moins trois caractères.'), findsOneWidget);
      await tester.tap(find.text('Libre'));
      await tester.pumpAndSettle();
      expect(find.byType(SoloPlaceSearch), findsNothing);
      expect(find.text('Rouler en mode Ride'), findsOneWidget);
      expect(find.text('Enregistrer uniquement'), findsOneWidget);
    },
  );
}
