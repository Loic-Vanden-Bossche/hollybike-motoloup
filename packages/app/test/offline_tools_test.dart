import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auto/auto_rescue.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/offline/device_trial.dart';
import 'package:hollybike/offline/field_layers.dart';
import 'package:hollybike/offline/group_plan_store.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/meeting_code.dart';
import 'package:hollybike/offline/mountain_exit.dart';
import 'package:hollybike/offline/offline_map.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/offline/rescue/shortcuts.dart';
import 'package:hollybike/offline/rescue_space.dart';
import 'package:hollybike/profile/rider/atlas_sketch.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart'
    show Permission, PermissionStatus;

import 'club_presets.dart';
import 'event/visual_helpers.dart';
import 'rescue_network_test.dart' show plan, start;
import 'roll_call_test.dart' show MovingGps, NoGps;

class _DisabledGps extends NoGps {
  @override
  Future<bool> isLocationServiceEnabled() async => false;
}

void main() {
  loadVisualFonts();
  late Directory folder;
  late OfflineLibrary library;
  late Pack pack;
  const note = ExitNote(
    'Pont des Moulins',
    'Retrouver le groupe au parking du pont.',
    45.043,
    6.012,
  );

  setUpAll(() async {
    folder = await Directory.systemTemp.createTemp('hollybike-mountain-');
    library = OfflineLibrary(
      directory: () async => folder,
      api: (_, [data]) async => {},
      live: () async => false,
    );
    await library.restore();
    pack = Pack(folder, {
      'event': 42,
      'name': 'La boucle des alpages',
      'bytes': 32400000,
      'map': {
        'terrain': 10,
        'files': {'r-10-520-340': 3400000},
      },
      'stations': [],
    });
    library.packs[42] = pack;
    await ExitNote.save(folder, 42, [note]);
    await File('${folder.path}/plan-42-2-3-published').writeAsString(
      '{"title":"Retour","meeting":"Pont des Moulins"}\n{"points":[[6.012,45.043,0],[6.017,45.045,460]]}',
    );
  });
  tearDownAll(() async {
    library.dispose();
    await folder.delete(recursive: true);
  });

  test('a code only compares against the same published outing, server, meeting and version', () {
    final server = meetingServer('club.example');
    final code = MeetingCode(server, 42, 2, 3, 601000, note.name);
    MeetingCode parse({String? text, String? host, int? event, int? time}) =>
        MeetingCode.parse(
          text ?? code.text,
          host ?? server,
          event ?? 42,
          time ?? 1000,
        );
    expect(parse().compare(3, note.name, true), isNull);
    expect(parse().compare(4, note.name, true), contains('Version'));
    expect(parse().compare(3, note.name, false), isNotNull);
    expect(parse().compare(3, 'Autre lieu', true), isNotNull);
    expect(() => parse(time: 601000), throwsFormatException);
    expect(() => parse(time: 999), throwsFormatException);
    expect(
      () => parse(host: meetingServer('other.example')),
      throwsFormatException,
    );
    expect(() => parse(event: 43), throwsFormatException);
    expect(() => parse(text: '{}'), throwsFormatException);
    expect(
      () => parse(text: code.text.replaceFirst(note.name, r'Pont\nRue')),
      throwsFormatException,
    );
  });

  test('a range requires enough time, discharge and an unplugged battery', () {
    final a = {'percent': 80, 'elapsed': 0, 'plugged': false};
    final b = {'percent': 78, 'elapsed': 300000, 'plugged': false};
    expect(measuredMinutes(a, b), (low: 136, high: 244));
    expect(measuredMinutes(a, {...b, 'percent': 79}), isNull);
    expect(
      measuredMinutes(
        {...a, 'charge': 4000000},
        {...b, 'charge': 3960000, 'percent': 79},
      ),
      isNotNull,
    );
    expect(measuredMinutes(a, {...b, 'elapsed': 299999}), isNull);
    expect(measuredMinutes(a, {...b, 'plugged': true}), isNull);
    expect(measuredMinutes({}, b), isNull);
  });

  test('local notes are private to the account and trip, layer settings to the activity', () async {
    final other = Directory('${folder.path}/other');
    expect(await ExitNote.load(other, 42), isEmpty);
    expect(await ExitNote.load(folder, 43), isEmpty);
    expect((await ExitNote.load(folder, 42)).single.label, '45.04300, 6.01200');
    expect(
      () => ExitNote.read({...note.json, 'lat': 91}),
      throwsFormatException,
    );
    final road = FieldLayers(folder, pack, 'road');
    await road.set('contours', true);
    final restored = FieldLayers(folder, pack, 'road');
    await restored.read();
    final mtb = FieldLayers(folder, pack, 'mtb');
    await mtb.read();
    expect(restored.enabled, contains('contours'));
    expect(mtb.enabled, isNot(contains('contours')));
    final script = await restored.script(false, guide: true);
    expect(script, startsWith('showField(guideMap,'));
    expect(script, contains(jsonEncode([note.lon, note.lat])));
    await restored.set('marks', false);
    expect(await restored.script(true), isNot(contains('6.012')));
  });

  test('Android Auto confirms a fresh selection at rest, never a choice after movement, expiry or a closure', () async {
    final original = plan();
    final guide = GuideSession(original);
    var now = 100000, starts = 0;
    var stopped = true;
    final bridge = AutoRescue(
      load: (_, session, stops) async => [
        LocalChoice(
          name: 'Retour',
          route: plan(),
          target: original.length,
          checked: DateTime(2026, 12, 10),
        ),
      ],
    );
    Map result = {};
    Future<void> run(String action) async {
      guide.accept(GuideFix(start, now, 4, 0, 0), now);
      await bridge.run(
        action,
        identity: const {'event': 42},
        guide: guide,
        stopped: () => stopped,
        now: () => now,
        send: (reply) => result = reply,
        launched: () => starts++,
      );
      now++;
    }

    Future<String> pick() async {
      await run('autoLocalReturns');
      return 'autoLocalGo:${result["choices"].first["key"]}';
    }

    final first = await pick();
    stopped = false;
    await run(first);
    stopped = true;
    await run(first);
    expect(starts, 0);
    final expired = await pick();
    now += 61000;
    await run(expired);
    expect(starts, 0);
    final stale = await pick();
    guide.blocked.add('1/2/3');
    await run(stale);
    expect(starts, 0);
    await run(await pick());
    expect(guide.local, isTrue);
    expect(starts, 1);
    await run('autoLocalCancel');
    expect(guide.local, isFalse);
    expect(guide.original, same(original));
  });

  Future<GlobalKey> show(
    WidgetTester t,
    Widget child, {
    Size size = const Size(390, 844),
    double scale = 1,
    ThemeData? theme,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    final gps = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = NoGps();
    addTearDown(() => GeolocatorPlatform.instance = gps);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: theme ?? HollyTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          debugShowCheckedModeBanner: false,
          home: child,
        ),
      ),
    );
    return key;
  }

  Future<void> waitFor(WidgetTester t, String label) async {
    for (var i = 0; i < 60 && find.text(label).evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 80));
    }
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text(label), findsOneWidget);
  }

  testWidgets('personal notes remain readable without GPS', (t) async {
    List? focused;
    final key = await show(
      t,
      MountainExit(
        library: library,
        pack: pack,
        focus: (point) => focused = point,
      ),
    );
    await waitFor(t, note.name);
    expect(find.text('Position indisponible'), findsOneWidget);
    expect(find.text('Copier mes coordonnées'), findsNothing);
    await capture(t, key, 'cols-sorties');
    await t.tap(find.byTooltip('Modifier ce repère'));
    await t.pumpAndSettle();
    expect(find.text('Enregistrer'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).at(1), '91');
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(find.text('Entre -90 et 90'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Retirer ce repère'));
    await t.pumpAndSettle();
    await t.tap(find.text('Annuler'));
    await t.pumpAndSettle();
    expect(find.text(note.name), findsOneWidget);
    await t.tap(find.text('Voir sur la carte'));
    await t.pumpAndSettle();
    expect(focused, [note.lon, note.lat]);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'without a map a saved note still shows its coordinates and actions',
    (t) async {
      await show(t, MountainExit(library: library, pack: pack, focus: null));
      await waitFor(t, note.name);
      expect(find.text('Voir sur la carte'), findsNothing);
      expect(find.text(note.label), findsOneWidget);
      expect(find.byTooltip('Modifier ce repère'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('no fabricated battery range at first launch', (t) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      rescueDevice,
      (call) async => 2351000000,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(rescueDevice, null));
    final key = await show(t, DeviceTrial(library: library));
    await waitFor(t, '2351 Mo libres');
    expect(find.textContaining('Aucune mesure'), findsOneWidget);
    await capture(t, key, 'cols-autonomie');
  });

  testWidgets('an unavailable GPS has an explicit recovery on a narrow phone', (
    t,
  ) async {
    final key = await show(
      t,
      DeviceTrial(library: library),
      size: const Size(320, 640),
      scale: 1.9,
      theme: HollyTheme.forClub(Brightness.light, presetClub('glacier')),
    );
    final start = find.text('Tester le mode économe');
    await waitFor(t, 'Aucune mesure exploitable sur ce téléphone.');
    await t.ensureVisible(start);
    await t.pumpAndSettle();
    await t.tap(start);
    await t.pumpAndSettle();
    GeolocatorPlatform.instance = _DisabledGps();
    await t.ensureVisible(find.text('Je suis à l’arrêt'));
    await t.pumpAndSettle();
    await t.tap(find.text('Je suis à l’arrêt'));
    await t.pumpAndSettle();
    final warning = find.textContaining(
      'Autorisez la localisation et activez le GPS',
    );
    expect(warning, findsOneWidget);
    await t.ensureVisible(warning);
    await t.pumpAndSettle();
    await capture(t, key, 'cols-autonomie-compact');
    t.view.physicalSize = const Size(640, 320);
    await t.pumpAndSettle();
    await t.ensureVisible(start);
    await t.pumpAndSettle();
    expect(start.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'an active trial shows progress and can be cancelled without a result',
    (t) async {
      const notifications = MethodChannel(
        'flutter.baseflow.com/permissions/methods',
      );
      const voice = MethodChannel('com.hollybike/guidance');
      final messenger = t.binding.defaultBinaryMessenger;
      var elapsed = 0;
      messenger.setMockMethodCallHandler(
        rescueDevice,
        (call) async => call.method == 'space'
            ? 2351000000
            : {
                'busy': false,
                'plugged': false,
                'percent': 80,
                'elapsed': elapsed,
                'dark': elapsed > 0,
              },
      );
      messenger.setMockMethodCallHandler(voice, (call) async => true);
      messenger.setMockMethodCallHandler(
        notifications,
        (call) async => {
          Permission.notification.value: PermissionStatus.granted.index,
        },
      );
      addTearDown(() {
        for (final channel in [rescueDevice, voice, notifications]) {
          messenger.setMockMethodCallHandler(channel, null);
        }
      });
      final key = await show(t, DeviceTrial(library: library));
      await waitFor(t, 'Aucune mesure exploitable sur ce téléphone.');
      await t.tap(find.text('Tester le mode économe'));
      await t.pumpAndSettle();
      final gps = MovingGps();
      GeolocatorPlatform.instance = gps;
      addTearDown(gps.fixes.close);
      await t.tap(find.text('Je suis à l’arrêt'));
      await t.pumpAndSettle();
      expect(find.text('Mesure en cours'), findsOneWidget);
      final finish = find.ancestor(
        of: find.text('Terminer la mesure'),
        matching: find.bySubtype<FilledButton>(),
      );
      expect(t.widget<FilledButton>(finish).onPressed, isNull);
      elapsed = 120000;
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.text('Durée · 2 min'), findsOneWidget);
      expect(find.text('Voix testée écran éteint'), findsOneWidget);
      await capture(t, key, 'cols-mesure');
      elapsed = 300000;
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(finish).onPressed, isNotNull);
      await t.tap(find.text('Annuler'));
      await t.pumpAndSettle();
      expect(find.text('Essai annulé.'), findsOneWidget);
      expect(find.text('Dernière estimation'), findsNothing);
      expect(gps.fixes.hasListener, isFalse);
    },
  );

  testWidgets('terrain panel lists the offline layers and their volume', (
    t,
  ) async {
    final layers = FieldLayers(folder, pack, 'gravel')
      ..junctionBytes = 1820000
      ..enabled.addAll(['contours', 'junctions']);
    final key = await show(
      t,
      Builder(
        builder: (context) => Scaffold(
          body: const AtlasSketch(
            atlas: RiderAtlas(
              traces: {
                0: [
                  [
                    (6.012, 45.043),
                    (6.013, 45.048),
                    (6.011, 45.053),
                    (6.015, 45.056),
                    (6.017, 45.045),
                    (6.012, 45.043),
                  ],
                ],
              },
            ),
          ),
          appBar: AppBar(
            title: Text(pack.title),
            actions: [
              IconButton(
                tooltip: 'Choisir les couches',
                icon: const Icon(Icons.layers_outlined),
                onPressed: () =>
                    showOfflineLayers(context, layers, () async {}),
              ),
            ],
          ),
        ),
      ),
    );
    await t.tap(find.byTooltip('Choisir les couches'));
    await t.pumpAndSettle();
    expect(find.text('Intersections'), findsOneWidget);
    expect(find.textContaining('1,8 Mo'), findsOneWidget);
    await capture(t, key, 'cols-couches');
    await t.tap(find.text('Intersections'));
    for (int i = 0; i < 30 && layers.enabled.contains('junctions'); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
    expect(layers.enabled, isNot(contains('junctions')));
    expect(layers.enabled, contains('contours'));
    await t.tap(find.text('Retour à la carte'));
    await t.pumpAndSettle();
    expect(find.text('Intersections'), findsNothing);
  });

  testWidgets(
    'the meeting dialog shows the saved place and a QR sized for a phone',
    (t) async {
      final key = await show(
        t,
        Scaffold(
          appBar: AppBar(title: Text(pack.title)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ShareMeeting(
                store: () async => GroupPlanStore(folder),
                event: 42,
                host: 'club.example',
                current: () => true,
              ),
            ],
          ),
        ),
      );
      await t.tap(find.text('Rendez-vous'));
      await t.pumpAndSettle();
      await t.tap(find.text('Afficher le code QR'));
      await t.pumpAndSettle();
      await t.tap(find.text('Je suis à l’arrêt'));
      await waitFor(t, 'Rendez-vous sur place');
      expect(find.text(note.name), findsOneWidget);
      await capture(t, key, 'cols-rendez-vous');
      expect(find.bySemanticsLabel('Code QR du rendez-vous'), findsOneWidget);
      await t.pump(const Duration(minutes: 10));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel('Code QR du rendez-vous'), findsNothing);
      expect(find.textContaining('Code expiré.'), findsOneWidget);
      expect(find.textContaining('Code valable jusqu’à'), findsNothing);
      await capture(t, key, 'cols-code-expire');
    },
  );
}
