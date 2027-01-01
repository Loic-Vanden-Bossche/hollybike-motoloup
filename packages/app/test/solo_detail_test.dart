import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/personal_sync.dart';
import 'package:hollybike/solo/field_journal.dart';
import 'package:hollybike/solo/solo_detail.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user_journey/debrief/ride_debrief.dart';
import 'package:material_ui/material_ui.dart';

import 'club_presets.dart';
import 'event/visual_helpers.dart';

class _Library extends OfflineLibrary {
  _Library(Directory directory)
    : super(
        session: (
          host: 'https://test.invalid',
          deviceId: 'demo',
          email: 'rider@test.invalid',
        ),
        api: (_, [data]) => fail('Unexpected synchronization'),
        live: () async => false,
        directory: () async => directory,
      ) {
    privateSync = PersonalSync(directory, 7, soloRides, api, notifyListeners);
  }

  @override
  int get personalOwner => 7;
}

void main() {
  loadVisualFonts();
  late Directory root;
  late _Library library;
  late GlobalKey key;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('hollybike-detail-');
    library = _Library(root);
    final tiles = PreviewTiles.shared;
    PreviewTiles.shared = PreviewTiles(
      fetch: (_, _) async => throw const SocketException('No network'),
    );
    addTearDown(() => PreviewTiles.shared = tiles);
    key = GlobalKey();
  });

  tearDown(() async {
    library.dispose();
    await root.delete(recursive: true);
  });

  Future<void> show(
    WidgetTester t, {
    bool local = false,
    Size size = const Size(390, 844),
    double scale = 1,
    ThemeData? theme,
  }) async {
    final date = DateTime(2026, 9, 20, 9, 21);
    await t.runAsync(() async {
      await File('${root.path}/ride.json').writeAsString(
        jsonEncode({
          'id': date.microsecondsSinceEpoch,
          'owner': 7,
          'name': 'Boucle du lac',
          'mode': 'loop',
          'meters': 43700,
          'seconds': 4982,
          'ascent': 501,
          'saved': true,
          if (!local) 'privateRevision': 1,
          'breaks': <int>[],
        }),
      );
      const points = [
        [584100, 4564600],
        [584300, 4565900],
        [581900, 4567100],
        [582300, 4568900],
        [580100, 4571700],
        [581400, 4575100],
        [584000, 4577400],
        [586700, 4578200],
        [588000, 4575100],
        [587100, 4572400],
        [589900, 4569900],
        [590000, 4566700],
        [588200, 4564500],
        [586700, 4563700],
        [584200, 4564900],
      ];
      final raw = StringBuffer('{}\n');
      for (final (i, p) in points.indexed) {
        raw.writeln(
          jsonEncode([
            date.millisecondsSinceEpoch + i * 350000,
            ...p,
            0,
            50,
            1000,
          ]),
        );
      }
      await File('${root.path}/track.open').writeAsString(raw.toString());
      for (final (i, season) in [
        'summer',
        'autumn',
        'spring',
        'winter',
      ].indexed) {
        final image = await rootBundle.load(
          'assets/images/placeholder_event_image_$season.jpg',
        );
        await File('${root.path}/photo-$i.jpg')
            .writeAsBytes(image.buffer.asUint8List());
      }
      library.soloRides.add(await SoloRide.read(root));
    });
    final ride = library.soloRides.single;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: theme ?? HollyTheme.dark,
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: key, child: child),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              child: const Text('Ouvrir'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => SoloDetail(library: library, ride: ride),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final context = t.element(find.text('Ouvrir'));
    await t.runAsync(() async {
      for (final photo in ride.photos) {
        final image = FileImage(photo);
        await precacheImage(image, context);
        if (!context.mounted) return;
        await precacheImage(
          ResizeImage.resizeIfNeeded(340, null, image),
          context,
        );
      }
    });
    await t.tap(find.text('Ouvrir'));
    await t.pumpAndSettle();
    if (size.height < 500) {
      await t.scrollUntilVisible(
        find.text('Distance'),
        110,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await waitFor(t, find.text('Bilan moto'));
  }

  testWidgets('A stored ride opens the field journal after restarting', (
    t,
  ) async {
    await show(
      t,
      theme: HollyTheme.forClub(Brightness.light, presetClub('grenat')),
    );
    await capture(t, key, 'ride-bilan-club');
    final note = find.text('Ajouter une note de terrain');
    await t.scrollUntilVisible(
      note,
      190,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      t.element(find.text('Exporter en GPX')),
      alignment: 0.25,
    );
    await t.pumpAndSettle();
    await capture(t, key, 'ride-export-club');
    await t.tap(note);
    await waitFor(t, find.byType(FieldJournal));
    expect(t.widget<FieldJournal>(find.byType(FieldJournal)).trace.length, 15);
  });

  testWidgets('Private photos expose export and deletion can be cancelled', (
    t,
  ) async {
    await show(t);
    await Scrollable.ensureVisible(
      t.element(find.text('Sauvegardée sur votre compte privé')),
      alignment: 0.14,
    );
    await t.pumpAndSettle();
    await capture(t, key, 'ride-balade');
    final photo = find.bySemanticsLabel('Ouvrir la photo 1 sur 4');
    await t.ensureVisible(photo);
    await t.pumpAndSettle();
    await capture(t, key, 'ride-photo');
    await t.tap(photo);
    await t.pumpAndSettle();
    expect(find.byTooltip('Exporter la photo'), findsOneWidget);
    await capture(t, key, 'ride-zoom');
    await t.tap(find.byTooltip('Supprimer cette photo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Annuler'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Fermer'));
    await t.pumpAndSettle();
    expect(library.soloRides.single.photos, hasLength(4));
    expect(photo.hitTestable(), findsOneWidget);
  });

  for (final (name, size) in [
    ('compact', const Size(320, 569)),
    ('landscape', const Size(540, 188)),
  ]) {
    testWidgets('Full private actions with large text · $name', (t) async {
      await show(t, size: size, scale: 1.9);
      final scroll = find.byType(Scrollable).first;
      for (final label in [
        'Bilan moto',
        'Exporter en GPX',
        'Créer une sortie du club',
        'Ajouter',
      ]) {
        final target = find.text(label);
        await t.scrollUntilVisible(target, 110, scrollable: scroll);
        await t.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget);
        if (label == 'Bilan moto') {
          await Scrollable.ensureVisible(t.element(target), alignment: .85);
          await t.pumpAndSettle();
          await capture(t, key, 'statistics-$name');
          await t.tap(target);
          await t.pumpAndSettle();
          await capture(t, key, 'report-$name');
          expect(t.getSize(find.byType(RideReport)).height, greaterThan(80));
          await t.tap(find.byTooltip('Fermer'));
          await t.pumpAndSettle();
        }
      }
      final photo = find.bySemanticsLabel('Ouvrir la photo 1 sur 4');
      await t.scrollUntilVisible(photo, 110, scrollable: scroll);
      await t.pumpAndSettle();
      await capture(t, key, 'gallery-$name');
      await t.tap(photo);
      await t.pumpAndSettle();
      expect(find.byTooltip('Fermer').hitTestable(), findsOneWidget);
      await capture(t, key, 'viewer-$name');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Local rides still require confirmation before backup', (
    t,
  ) async {
    await show(t, local: true);
    final save = find.text('Sauvegarder sur mon compte');
    await capture(t, key, 'ride-local');
    await t.tap(save);
    await t.pumpAndSettle();
    expect(find.text('Synchroniser'), findsOneWidget);
    await capture(t, key, 'ride-confirmer');
    await t.tap(find.text('Garder en local'));
    await t.pumpAndSettle();
    expect(library.soloRides.single.synced, isFalse);
  });
}

Future<void> waitFor(WidgetTester t, Finder target) async {
  for (int i = 0; i < 80 && target.evaluate().isEmpty; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump();
  }
  expect(target, findsOneWidget);
  await t.pumpAndSettle();
}
