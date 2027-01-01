import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/personal_sync.dart';
import 'package:hollybike/solo/retained_photos.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_view/photo_view.dart';

import 'club_presets.dart';
import 'event/visual_helpers.dart';

class _Library extends Fake with ChangeNotifier implements OfflineLibrary {
  @override
  bool get closed => false;
  @override
  int get personalOwner => 7;
  @override
  PersonalSync? privateSync;

  void changeAccount() {
    privateSync = null;
    notifyListeners();
  }

  void removePhoto(File file) {
    privateSync!.retainedPhotos.remove(file);
    notifyListeners();
  }
}

class _Album extends Fake implements PersonalSync {
  _Album(this.library, this.retainedPhotos);
  final _Library library;
  @override
  final List<File> retainedPhotos;
  @override
  int get owner => 7;
  @override
  Future<void> deleteRetained(File file) async => library.removePhoto(file);
}

void main() {
  loadVisualFonts();
  late Directory root;
  late _Library library;
  late _Album album;
  late GlobalKey key;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('hollybike-retained-');
    final files = <File>[];
    for (final season in ['summer', 'autumn', 'spring', 'winter']) {
      final image = await rootBundle.load(
        'assets/images/placeholder_event_image_$season.jpg',
      );
      files.add(
        await File('${root.path}/$season.jpg')
            .writeAsBytes(image.buffer.asUint8List()),
      );
    }
    library = _Library();
    album = _Album(library, files);
    library.privateSync = album;
    key = GlobalKey();
  });

  tearDown(() async {
    library.dispose();
    await root.delete(recursive: true);
  });

  Future<void> show(WidgetTester t, {bool landscape = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = landscape
        ? const Size(500, 177)
        : const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: landscape
            ? HollyTheme.forClub(Brightness.light, presetClub('grenat'))
            : HollyTheme.dark,
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(landscape ? 2 : 1)),
          child: RepaintBoundary(key: key, child: child),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              child: const Text('Ouvrir'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => RetainedPhotos(library: library, sync: album),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final context = t.element(find.text('Ouvrir'));
    await t.runAsync(() async {
      for (final photo in album.retainedPhotos) {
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
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  testWidgets('a private copy can be viewed, kept or explicitly deleted', (
    t,
  ) async {
    await show(t);
    expect(find.text('4 PHOTOS'), findsOneWidget);
    await capture(t, key, 'photos-conservees');
    await tap(t, find.bySemanticsLabel('Ouvrir la photo 1 sur 4'));
    expect(find.byType(PhotoView), findsOneWidget);
    expect(find.byTooltip('Exporter la photo'), findsOneWidget);
    await capture(t, key, 'photo-privee');
    await tap(t, find.byTooltip('Supprimer cette photo'));
    await tap(t, find.text('Annuler'));
    expect(album.retainedPhotos, hasLength(4));
    await tap(t, find.byTooltip('Fermer'));
    expect(find.text('4 PHOTOS'), findsOneWidget);
    while (album.retainedPhotos.length > 1) {
      library.removePhoto(album.retainedPhotos.last);
    }
    await t.pumpAndSettle();
    expect(find.text('1 PHOTO'), findsOneWidget);
    await tap(t, find.bySemanticsLabel('Ouvrir la photo 1 sur 1'));
    await tap(t, find.byTooltip('Supprimer cette photo'));
    await tap(t, find.text('Supprimer'));
    expect(album.retainedPhotos, isEmpty);
    expect(find.text('Aucune photo conservée'), findsOneWidget);
    await capture(t, key, 'photos-vide');
    await tap(t, find.text('Retour'));
    expect(find.text('Ouvrir'), findsOneWidget);
  });

  testWidgets('the privacy notice scrolls away in short landscape at 200%', (
    t,
  ) async {
    await show(t, landscape: true);
    final photo = find.bySemanticsLabel('Ouvrir la photo 4 sur 4');
    await t.scrollUntilVisible(photo, 80);
    await t.pumpAndSettle();
    await capture(t, key, 'photos-paysage');
    await t.tap(photo);
    await t.pumpAndSettle();
    expect(find.byType(PhotoView), findsOneWidget);
    await tap(t, find.byTooltip('Fermer'));
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'switching accounts hides the viewer and blocks pending deletion',
    (t) async {
      await show(t);
      await tap(t, find.bySemanticsLabel('Ouvrir la photo 1 sur 4'));
      await tap(t, find.byTooltip('Supprimer cette photo'));
      library.changeAccount();
      await t.pumpAndSettle();
      await tap(t, find.text('Supprimer'));
      expect(album.retainedPhotos, hasLength(4));
      expect(find.byType(PhotoView), findsNothing);
      expect(find.text('Compte modifié'), findsOneWidget);
      expect(find.byTooltip('Exporter la photo'), findsNothing);
    },
  );
}
