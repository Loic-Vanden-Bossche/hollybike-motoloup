import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'club_presets.dart';
import 'event/visual_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  late Directory dir;
  late OfflineLibrary library;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('solo-start');
    library = OfflineLibrary(
      session: (
        host: 'https://test.invalid',
        email: 'rider@example.invalid',
        deviceId: 'demo',
      ),
      api: (_, [data]) => fail('Unexpected synchronization'),
      live: () async => false,
      directory: () async => dir,
    );
  });
  tearDown(() async {
    library.dispose();
    await dir.delete(recursive: true);
  });

  Future<GlobalKey> open(
    WidgetTester t,
    SoloMode mode, {
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        theme: switch (mode) {
          SoloMode.free => HollyTheme.forClub(
            Brightness.dark,
            presetClub('glacier'),
          ),
          SoloMode.destination => HollyTheme.forClub(
            Brightness.light,
            presetClub('glacier'),
          ),
          _ => HollyTheme.light,
        },
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: RepaintBoundary(key: key, child: child),
        ),
        home: const SizedBox.shrink(),
        initialRoute: '/solo',
        routes: {
          '/solo': (_) =>
              SoloPage(library: library, owner: 7, initialMode: mode),
        },
      ),
    );
    await t.pumpAndSettle();
    return key;
  }

  for (final (mode, file, action) in [
    (SoloMode.free, 'ride-libre', 'Enregistrer uniquement'),
    (SoloMode.loop, 'ride-boucle', 'Proposer une boucle'),
    (SoloMode.destination, 'ride-destination', 'Sans autoroute'),
  ]) {
    testWidgets('a rider can reach $action without scrolling', (t) async {
      final key = await open(t, mode);
      await capture(t, key, file);
      expect(find.text(action).hitTestable(), findsOneWidget);
      if (mode == SoloMode.destination) {
        expect(find.byTooltip('Rechercher').hitTestable(), findsOneWidget);
      }
    });
  }

  testWidgets('a small phone has room for both start actions', (t) async {
    await open(t, SoloMode.free, size: const Size(320, 600));
    expect(find.text('Rouler en mode Ride').hitTestable(), findsOneWidget);
    expect(find.text('Enregistrer uniquement').hitTestable(), findsOneWidget);
  });

  testWidgets('show the three modes before a full screen of large text', (
    t,
  ) async {
    final key = await open(
      t,
      SoloMode.free,
      size: const Size(320, 568),
      scale: 2,
    );
    await capture(t, key, 'depart-texte-agrandi');
    for (final mode in ['Libre', 'Destination', 'Boucle']) {
      expect(find.text(mode).hitTestable(), findsOneWidget);
    }
    final privacy = find.textContaining('Le club ne voit pas votre position');
    final start = find.text('Rouler en mode Ride');
    // Keep the notice in view while comparing the two positions. Scrolling
    // straight to the button can dispose the previous ListView children.
    await t.ensureVisible(privacy);
    await t.pumpAndSettle();
    expect(privacy.hitTestable(), findsOneWidget);
    expect(t.getRect(privacy).bottom, lessThan(t.getRect(start).top));
    await t.ensureVisible(start);
    await t.pumpAndSettle();
    expect(start.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a typed destination survives a rotation', (t) async {
    await open(t, SoloMode.destination);
    final field = find.byType(TextField);
    await t.enterText(field, 'La Motte-Servolex');
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(844, 390);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(field).controller!.text, 'La Motte-Servolex');
    expect(t.takeException(), isNull);
  });

  testWidgets('an invalid query remains readable at 200%', (t) async {
    final key = await open(
      t,
      SoloMode.destination,
      size: const Size(320, 568),
      scale: 2,
    );
    final search = find.byType(TextField);
    await t.scrollUntilVisible(
      search,
      130,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.enterText(search, 'La');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Rechercher'));
    await t.pumpAndSettle();
    await capture(t, key, 'ride-big-error');
    expect(
      find.text('Saisissez au moins trois caractères.').hitTestable(),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('search reveals the first result in short landscape', (t) async {
    await http.runWithClient(
      () => open(
        t,
        SoloMode.destination,
        size: const Size(568, 320),
        scale: 1.75,
      ),
      () => MockClient(
        (_) async => http.Response('''{"features":[
        {"properties":{"name":"Lac du Bourget"},"geometry":{"coordinates":[5.91,45.55]}},
        {"properties":{"name":"Lac du Mont-Cenis"},"geometry":{"coordinates":[6.95,45.22]}}
      ]}''', 200),
      ),
    );
    final search = find.byType(TextField);
    await t.scrollUntilVisible(
      search,
      130,
      scrollable: find.byType(Scrollable).first,
    );
    await t.enterText(search, 'Lac');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Rechercher'));
    await t.pumpAndSettle();
    expect(find.text('Lac du Bourget').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
