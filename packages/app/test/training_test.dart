import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/season/training/training.dart';
import 'package:hollybike/season/training/training_run.dart';
import 'package:hollybike/season/training/sensors.dart';
import 'package:hollybike/season/training/guide_workout.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const session = <String, dynamic>{
  'id': 9,
  'name': 'Préparer les alpages',
  'activity': 'road',
  'blocks': [
    {'name': 'Échauffement', 'unit': 'seconds', 'target': 300, 'repeat': 1},
    {'name': 'Cadence souple', 'unit': 'seconds', 'target': 180, 'repeat': 4},
    {'name': 'Retour au calme', 'unit': 'seconds', 'target': 180, 'repeat': 1},
  ],
};
const distance = <String, dynamic>{
  'id': 12,
  'name': 'Montée',
  'activity': 'mtb',
  'blocks': [
    {'name': 'Départ', 'unit': 'seconds', 'target': 10, 'repeat': 1},
    {'name': 'Ascension', 'unit': 'meters', 'target': 100, 'repeat': 2},
  ],
};

class MemoryRun extends TrainingStore {
  JsonMap? stored;
  MemoryRun([this.stored]) : super('t', 9);
  @override
  Future<JsonMap?> read() async => stored;
  @override
  Future<void> write(JsonMap? data) async {
    stored = data;
  }
}

void main() {
  loadVisualFonts();
  test('a phone lock can delay ticks across several blocks without extending the workout', () {
    final run = TrainingRun(session, start: 0, indoor: true);
    run.tick(690000, location: {'lon': -1.0, 'lat': 1.0}, delta: 100);
    expect(run.completed, 3);
    expect(run.remaining, 150);
    expect(run.laps.map((l) => l['seconds']), [300, 180, 180]);
    expect(run.samples.single.keys, ['seconds']);
    expect(run.meters, isNull);
    run.tick(1400000);
    expect(run.seconds, 1200);
    expect(run.complete, isTrue);
    run.declareTotal(15000);
    expect(run.result['declared'], isTrue);
    expect(run.result['meters'], 15000);
    expect(run.result['indoor'], isTrue);
  });

  test('GPS-only distance laps split at crossings without adding missing sensor readings', () {
    final run = TrainingRun(distance, start: 0, indoor: false);
    run.tick(10000, delta: 25);
    run.tick(22000, delta: 120, location: {'lon': 1.0, 'lat': 45.0});
    run.tick(32000, delta: 100);
    expect(run.laps.map((l) => l['meters']), [25, 100, 100]);
    expect(run.laps.map((l) => l['seconds']), [10, 10, 10]);
    expect(run.meters, 225);
    expect(run.samples[1]['lat'], 45);
    expect(run.samples.last.containsKey('power'), isFalse);
  });

  test('approaching a turn suppresses vibration, preserves transition and exposes new state', () {
    final run = TrainingRun(session, start: 0, indoor: false)
      ..navigating = true;
    run.guidance(299000, quiet: true);
    expect(run.tick(300000), isFalse);
    expect(run.completed, 1);
    expect(run.title, 'Cadence souple · 1/4');
    run.guidance(301000, quiet: false);
    expect(run.canPulse(302000), isFalse);
    expect(run.tick(480000), isTrue);
  });

  test(
    'speed gaps cannot create distance and manual indoor laps remain declared',
    () {
      final run = TrainingRun(distance, start: 0, indoor: true);
      run.tick(10000);
      run.tick(11000, metrics: {'speed': 36.0, 'cadence': 95});
      run.tick(12000, metrics: {'speed': 36.0});
      expect(run.meters, 10);
      run.tick(13000);
      run.tick(14000, metrics: {'speed': 36.0});
      expect(run.meters, 10);
      expect(run.samples[3]['speed'], isNull);
      run.declareBlock();
      expect(run.declared, isTrue);
      expect(run.meters, 100);
      run.stop();
      expect(run.laps.last['state'], 'partial');
    },
  );

  test('a paused session resumes only the elapsed part and repetitions cannot double completion', () {
    final run = TrainingRun(session, start: 0, indoor: false);
    run.tick(160000);
    run.skip(repeat: true);
    run.tick(180000);
    run.pause();
    final restored = TrainingRun.restore(
      session,
      jsonDecode(jsonEncode(run.checkpoint(session))),
    );
    expect(restored.paused, isTrue);
    expect(restored.remaining, 280);
    restored.resume(3000000);
    restored.tick(3280000);
    expect(restored.completed, 1);
    expect(restored.laps.first['state'], 'partial');
    expect(restored.seconds, 460);
    restored.stop();
    final data = restored.checkpoint(session);
    expect(TrainingRun.restore(session, data).finished, isTrue);
    expect(() => TrainingRun.restore(distance, data), throwsFormatException);
  });

  test('sensors belong to the selected bike and the same value is not sampled again', () {
    final sensors = BikeSensors('scope', 'c:road:Tour');
    final link = SensorLink('A', 'Pédales', [0x1818])..state = 'ready';
    sensors.links['A'] = link;
    link.receive({'power': 230, 'battery': 85}, 1000);
    expect(sensors.sample(1000), {'power': 230});
    expect(sensors.sample(2000), isEmpty);
    expect(sensors.display(2000), {'power': 230});
    expect(sensors.display(6000), isEmpty);
    link.state = 'lost';
    expect(sensors.display(2100), isEmpty);
    link.state = 'ready';
    expect(sensors.display(2200), isEmpty);
    link.receive({'power': 192}, 2300);
    expect(sensors.sample(2400, since: 2350), isEmpty);
    link.receive({'power': 178}, 2500);
    expect(sensors.sample(2600), {'power': 178});
    expect(link.association.containsKey('battery'), isFalse);
    expect(link.association.containsKey('power'), isFalse);
    sensors.dispose();
  });

  test('local checkpoint writes are serialized and never cross accounts or session IDs', () async {
    final folder = await Directory.systemTemp.createTemp('hollybike-session-');
    addTearDown(() => folder.delete(recursive: true));
    TrainingStore save(String owner, int id) =>
        TrainingStore(owner, id, directory: () async => folder);
    final store = save('local', 9);
    final run = TrainingRun(session, start: 0, indoor: true);
    final a = store.write(run.checkpoint(session));
    run.tick(500000);
    await Future.wait([a, store.write(run.checkpoint(session))]);
    expect((await store.read())!['seconds'], 500);
    expect(await save('other', 9).read(), isNull);
    expect(await save('local', 10).read(), isNull);
    await store.write(null);
    expect(await store.read(), isNull);
  });

  test(
    'a long ride keeps gaps when compacted and breaks the curve on resume',
    () {
      final run = TrainingRun(
        {
          ...session,
          'blocks': [
            {
              'name': 'Endurance',
              'target': 18000,
              'unit': 'seconds',
              'repeat': 1,
            },
          ],
        },
        start: 0,
        indoor: true,
      );
      for (var i = 1; i <= 7202; i++) {
        run.tick(i * 1000, metrics: {if (i != 2222) 'power': 90});
      }
      expect(run.samples.length, lessThan(7200));
      expect(
        run.samples.firstWhere((s) => s['seconds'] == 2223)['power'],
        isNull,
      );
      run.pause();
      run.resume(9000000);
      expect(run.samples.last.containsKey('power'), isFalse);
      run.tick(9003000, metrics: {'power': 123});
      expect(run.seconds, 7205);
      expect(run.samples.last['power'], 123);
    },
  );

  late GlobalKey key;
  Future<void> render(WidgetTester t, Widget body) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    key = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: HollyTheme.dark,
        builder: (_, child) => RepaintBoundary(key: key, child: child),
        home: body,
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'a discovered device remains separate from a linked sensor with timestamped readings',
    (t) async {
      final sensors = BikeSensors('example', 'c:road:Bleu des cols');
      final link = SensorLink('A', 'Pédalier de Nora', [0x1818])
        ..state = 'ready';
      link.receive({
        'power': 197,
        'cadence': 87,
        'battery': 76,
      }, DateTime.now().millisecondsSinceEpoch);
      sensors.links['A'] = link;
      sensors.found['B'] = SensorLink('B', 'Ceinture cardio', [0x180d]);
      await render(t, SensorPage(sensors: sensors, initialize: false));
      expect(find.text('197 W'), findsNothing);
      expect(find.textContaining('197 W'), findsOneWidget);
      expect(find.text('Dissocier'), findsOneWidget);
      expect(sensors.links.length, 1);
      await capture(t, key, 'training-capteurs');
    },
  );

  testWidgets(
    'starting indoors requests no location and records no map coordinates',
    (t) async {
      final gps = <String>[];
      const geo = MethodChannel('flutter.baseflow.com/geolocator_android');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(geo, (request) async {
        gps.add(request.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(geo, null));
      final store = MemoryRun();
      await render(
        t,
        TrainingPage(
          scope: 'example',
          session: session,
          bikes: const [],
          submit: (_) async => true,
          store: store,
        ),
      );
      await t.tap(find.text('En intérieur'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Démarrer en intérieur'));
      await t.pumpAndSettle();
      await capture(t, key, 'training-depart');
      await t.tap(find.text('Démarrer en intérieur'));
      await t.pumpAndSettle();
      expect(find.text('Temps restant'), findsOneWidget);
      expect(store.stored!['indoor'], isTrue);
      expect(gps, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
      expect(store.stored!['samples'], isEmpty);
    },
  );

  testWidgets(
    'the indoor meter and the stop-only controls show block and sensor state',
    (t) async {
      final run = TrainingRun(session, start: 0, indoor: true)..tick(585000);
      await render(
        t,
        Builder(
          builder: (ctx) => EventWorkspace(
            title: 'En intérieur',
            body: TrainingDashboard(
              run: run,
              title: session['name'],
              metrics: const {'cadence': 82, 'heart': 141, 'power': 187},
              sensors: '2 sur 2 connectés',
              onCommands: () => workoutControls(ctx, run, locked: () => false),
            ),
          ),
        ),
      );
      expect(find.text('01:15'), findsOneWidget);
      expect(find.text('Cadence souple · 2/4'), findsOneWidget);
      await capture(t, key, 'training-interieur');
      await t.tap(find.text('Gérer le bloc'));
      await t.pumpAndSettle();
      await capture(t, key, 'training-options');
      await t.tap(find.text('Répéter le bloc'));
      await t.pumpAndSettle();
      expect(run.remaining, 180);
      expect(run.laps.last['state'], 'partial');
    },
  );

  testWidgets(
    'finished workout keeps gaps in charts and an interrupted upload is resumable',
    (t) async {
      final run = TrainingRun(
        session,
        start: 0,
        indoor: true,
        bike: 'c:road:Bleu des cols',
      );
      for (var i = 1; i <= 180; i++) {
        run.tick(
          i * 4000,
          metrics: {
            if (i < 60 || i > 80) 'cadence': 85 + i % 8 - i % 3,
            if (i < 90) 'heart': 112 + i % 8,
          },
        );
      }
      run.stop();
      final store = MemoryRun(run.checkpoint(session));
      final actions = <JsonMap>[];
      await render(
        t,
        TrainingPage(
          scope: 'example',
          session: session,
          bikes: const [],
          store: store,
          submit: (body) async {
            actions.add(body);
            return false;
          },
        ),
      );
      expect(find.text('3 blocs sur 6'), findsOneWidget);
      expect(find.textContaining('159 mesures'), findsOneWidget);
      await capture(t, key, 'training-bilan');
      await t.tap(find.text('Enregistrer le bilan'));
      await t.pumpAndSettle();
      expect(actions.single['action'], 'finish');
      expect(store.stored!['finished'], true);
      expect(find.textContaining('Envoi non confirmé'), findsOneWidget);
    },
  );

  testWidgets('guidance hides workout controls while riding', (t) async {
    final run = TrainingRun(session, start: 0, indoor: false)..tick(585000);
    await render(
      t,
      Scaffold(
        body: SizedBox(
          height: 56,
          child: GuideWorkout(run: run, locked: () => true, day: false),
        ),
      ),
    );
    expect(find.text('01:15'), findsOneWidget);
    expect(find.byIcon(Icons.tune_rounded), findsNothing);
  });
}
