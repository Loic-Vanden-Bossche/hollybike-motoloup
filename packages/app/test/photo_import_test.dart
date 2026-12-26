import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_my_images_event.dart';
import 'package:hollybike/event/widgets/images/event_image_picker_modal.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/image/widgets/image_picker/photo_source.dart'
    show additionalPhotos;
import 'package:hollybike/image/widgets/image_picker/profile_crop.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  final profile = File('assets/images/placeholder_profile_picture.jpg')
      .absolute;
  final photos = [
    for (final season in ['spring', 'autumn', 'winter'])
      File('assets/images/placeholder_event_image_$season.jpg').absolute,
  ];
  final sources = <ImageSource>[];
  final submissions = <List<File>>[];
  late Future<List<File>> Function() choose;
  late Future<void> Function() submit;
  late bool share;

  Future<GlobalKey> open(
    WidgetTester t,
    PhotoPurpose purpose, {
    bool light = false,
    bool compact = false,
    bool isImagesPublic = true,
    File? avatar,
    bool Function()? canPick,
  }) async {
    sources.clear();
    submissions.clear();
    submit = () async {};
    share = true;
    final files = switch (purpose) {
      PhotoPurpose.profile => [avatar ?? profile],
      PhotoPurpose.memories => photos,
      _ => [photos.first],
    };
    choose = () async => files;
    final key = GlobalKey();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = compact ? const Size(320, 640) : const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: light ? HollyTheme.light : HollyTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: const EdgeInsets.only(top: 36, bottom: 22),
              textScaler: TextScaler.linear(compact ? 1.8 : 1),
            ),
            child: child!,
          ),
          home: const Scaffold(body: SizedBox.expand(child: RideBackdrop())),
        ),
      ),
    );
    final context = t.element(find.byType(Scaffold));
    await t.runAsync(() async {
      for (final file in files) {
        await precacheImage(photoPreviewProvider(file, purpose), context);
      }
    });
    if (!context.mounted) throw StateError('Écran de test démonté');
    showPhotoSheet<void>(
      context,
      builder: (_) => StatefulBuilder(
        builder: (_, update) {
          return ImagePickerModal(
            purpose: purpose,
            canPick: canPick,
            options: purpose == PhotoPurpose.memories
                ? PhotoImportOptions(
                    isImagesPublic: isImagesPublic,
                    onAudienceChanged: (v) => update(() => isImagesPublic = v),
                    shareLocation: share,
                    onLocationChanged: (value) => update(() => share = value),
                  )
                : null,
            picker: (source) {
              sources.add(source);
              return choose();
            },
            onSubmit: (files) async {
              submissions.add(List.of(files));
              await submit();
            },
          );
        },
      ),
    );
    await t.pumpAndSettle();
    return key;
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  test(
    'Un envoi ne se termine ni sur un autre succès ni sur un autre échec',
    () async {
      final stream = StreamController<Object?>.broadcast();
      final first = UploadEventImages(images: photos, shareLocation: false);
      final second = UploadEventImages(images: photos, shareLocation: true);
      final active = first.waitForUpload(stream.stream);
      final interrupted = second.waitForUpload(stream.stream);
      stream.add(Object());
      first.completeUpload(true);
      await active;
      final failure = expectLater(interrupted, throwsStateError);
      await stream.close();
      await failure;
      expect(stream.hasListener, isFalse);
    },
  );

  test('Deux copies Android identiques ne doublent pas la sélection', () async {
    final dir = await Directory.systemTemp.createTemp('hollybike_picker_');
    addTearDown(() => dir.delete(recursive: true));
    final first = await File('${dir.path}/1.jpg').writeAsBytes([1, 2, 3]);
    final copy = await first.copy('${dir.path}/2.jpg');
    final other = await File('${dir.path}/3.jpg').writeAsBytes([1, 2, 4]);
    final added = await additionalPhotos({first.path: first}, [copy, other]);
    expect(added.single.path, other.path);
  });

  testWidgets('Le cadrage circulaire est respecté dans le fichier PNG', (
    t,
  ) async {
    final key = await open(t, PhotoPurpose.profile, avatar: photos.first);
    await tap(t, find.text('Galerie'));
    final crop = find.byType(ProfileCrop);
    final state = t.state<ProfileCropState>(crop);
    final original = await t.runAsync(state.png);
    final decoded = img.decodePng(original!)!;
    expect((decoded.width, decoded.height), (256, 256));
    expect(decoded.getPixel(0, 0).a, 0);
    expect(decoded.getPixel(128, 128).a, 255);
    await t.timedDrag(
      crop,
      const Offset(-58, 0),
      const Duration(milliseconds: 650),
    );
    await t.pumpAndSettle();
    final shifted = await t.runAsync(state.png);
    await capture(t, key, 'photo-recadrage');
    expect(shifted, isNot(orderedEquals(original)));
    await t.tap(crop);
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(crop);
    await t.pumpAndSettle();
    expect(await t.runAsync(state.png), orderedEquals(original));
  });

  testWidgets('Profil · aperçu, annulation du choix et envoi volontaire', (
    t,
  ) async {
    final key = await open(t, PhotoPurpose.profile);
    await capture(t, key, 'photo-profil');
    await tap(t, find.text('Prendre une photo'));
    await capture(t, key, 'photo-profil-selection');
    choose = () async => [];
    await tap(t, find.text('Galerie'));
    expect(sources, [ImageSource.camera, ImageSource.gallery]);
    expect(submissions, isEmpty);
    await t.tap(find.text('Utiliser cette photo'));
    await t.pump();
    expect(submissions.single, [profile]);
  });

  for (final (name, light, compact, public) in [
    ('nuit', false, false, true),
    ('jour', true, false, false),
    ('etroit', false, true, true),
  ]) {
    testWidgets(
      'Souvenirs · sélection multiple et retrait individuel · $name',
      (t) async {
        final key = await open(
          t,
          PhotoPurpose.memories,
          light: light,
          compact: compact,
          isImagesPublic: public,
        );
        expect(
          t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isTrue,
        );
        final audience = find.byType(PhotoImportOptions);
        expect(t.widget<PhotoImportOptions>(audience).isImagesPublic, public);
        expect(find.textContaining('déjà importées'), findsOneWidget);
        expect(find.textContaining('carte de la sortie'), findsOneWidget);
        await capture(t, key, 'photo-partage-$name');
        await tap(t, find.text('Galerie'));
        expect(find.text('Ajouter 3 photos'), findsOneWidget);
        await capture(t, key, 'photo-souvenirs-$name');
        await tap(t, find.text(public ? 'Inscrits uniquement' : 'Tout le club'));
        expect(t.widget<PhotoImportOptions>(audience).isImagesPublic, !public);
        choose = () async => [File(photos.first.path)];
        await tap(t, find.text('Galerie'));
        expect(find.text('Ajouter 3 photos'), findsOneWidget);
        await tap(t, find.byTooltip('Retirer la photo 2'));
        await tap(t, find.byTooltip('Retirer la photo 1'));
        expect(share, isTrue);
        await tap(t, find.byType(Checkbox));
        expect(share, isFalse);
        expect(find.textContaining('retirées avant l’envoi'), findsOneWidget);
        expect(find.textContaining('carte de la sortie'), findsNothing);
        expect(t.widget<PhotoImportOptions>(audience).isImagesPublic, !public);
        final add = find.text('Ajouter 1 photo');
        await t.ensureVisible(add);
        await t.pumpAndSettle();
        if (compact) await capture(t, key, 'photo-souvenirs-etroit-bas');
        expect(submissions, isEmpty);
        await t.tap(add);
        await t.pump();
        expect(submissions.single, [photos.last]);
        expect(share, isFalse);
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final purpose in PhotoPurpose.values.where(
    (purpose) => !purpose.multiple && purpose != PhotoPurpose.profile,
  )) {
    testWidgets('Aperçu unique et abandon · ${purpose.name}', (t) async {
      final key = await open(t, purpose);
      expect(find.text(purpose.title), findsOneWidget);
      await tap(t, find.text('Galerie'));
      expect(find.text(purpose.action), findsOneWidget);
      await capture(t, key, 'photo-${purpose.name}');
      await tap(t, find.bySemanticsLabel('Agrandir la photo 1'));
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tap(t, find.byType(CloseButton));
      await tap(t, find.byTooltip('Retirer la photo'));
      expect(find.byTooltip('Retirer la photo'), findsNothing);
      await tap(t, find.byTooltip('Fermer'));
      expect(find.byType(ImagePickerModal), findsNothing);
      expect(submissions, isEmpty);
    });
  }

  testWidgets('La balade vérifie encore le droit d’ajout à la validation', (
    t,
  ) async {
    var stopped = true;
    await open(t, PhotoPurpose.ride, canPick: () => stopped);
    await tap(t, find.text('Prendre une photo'));
    stopped = false;
    await tap(t, find.text('Ajouter à la balade'));
    expect(find.byType(ImagePickerModal), findsNothing);
    expect(submissions, isEmpty);
  });

  testWidgets('Galerie indisponible puis nouvel essai sur la même feuille', (
    t,
  ) async {
    final key = await open(t, PhotoPurpose.profile);
    choose = () async => throw PlatformException(code: 'gallery_unavailable');
    await tap(t, find.text('Galerie'));
    expect(t.takeException(), isNull);
    expect(submissions, isEmpty);
    await capture(t, key, 'photo-galerie-erreur');
    choose = () async => [profile];
    await tap(t, find.text('Galerie'));
    await tap(t, find.text('Utiliser cette photo'));
    expect(submissions.single, [profile]);
  });

  testWidgets('Un retour tardif du sélecteur après fermeture est ignoré', (
    t,
  ) async {
    await open(t, PhotoPurpose.profile);
    final pending = Completer<List<File>>();
    choose = () => pending.future;
    await t.tap(find.text('Galerie'));
    await t.pump();
    Navigator.of(t.element(find.byType(ImagePickerModal))).pop();
    await t.pumpAndSettle();
    pending.complete([profile]);
    await t.pumpAndSettle();
    expect(find.byType(ImagePickerModal), findsNothing);
    expect(submissions, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('Double appui et nouvel essai sans rouvrir la galerie', (
    t,
  ) async {
    final key = await open(t, PhotoPurpose.memories);
    final pending = Completer<List<File>>();
    choose = () => pending.future;
    final gallery = t.getCenter(find.text('Galerie'));
    await t.tapAt(gallery);
    await t.tapAt(gallery);
    expect(sources, [ImageSource.gallery]);
    pending.complete(photos);
    await t.pumpAndSettle();
    final upload = Completer<void>();
    submit = () => upload.future;
    final button = t.getCenter(find.text('Ajouter 3 photos'));
    await t.tapAt(button);
    await t.tapAt(button);
    await t.pump();
    expect(submissions, [photos]);
    await capture(t, key, 'photo-envoi');
    await t.binding.handlePopRoute();
    await t.drag(find.text('Photos de la sortie'), const Offset(0, 480));
    await t.pump(const Duration(milliseconds: 450));
    expect(find.text('Envoi en cours…'), findsOneWidget);
    upload.completeError(StateError('Échec de l’envoi.'));
    await t.pumpAndSettle();
    expect(find.text('Envoi impossible. Réessayez.'), findsOneWidget);
    await capture(t, key, 'photo-erreur');
    submit = () async {};
    await tap(t, find.text('Ajouter 3 photos'));
    expect(submissions, [photos, photos]);
    expect(sources, [ImageSource.gallery]);
    expect(find.byType(ImagePickerModal), findsNothing);
  });

  testWidgets('Un succès ferme uniquement la feuille sous un autre écran', (
    t,
  ) async {
    await open(t, PhotoPurpose.cover);
    await tap(t, find.text('Galerie'));
    final upload = Completer<void>();
    submit = () => upload.future;
    await t.tap(find.text('Utiliser en couverture'));
    await t.pump();
    final nav = Navigator.of(t.element(find.byType(ImagePickerModal)));
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Autre écran')),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    upload.complete();
    await t.pumpAndSettle();
    expect(find.text('Autre écran'), findsOneWidget);
    nav.pop();
    await t.pumpAndSettle();
    expect(find.byType(ImagePickerModal), findsNothing);
    expect(submissions, hasLength(1));
  });

  testWidgets('Balayer le titre ferme la feuille hors envoi', (t) async {
    await open(t, PhotoPurpose.ride);
    await t.drag(find.text('Photo de la balade'), const Offset(0, 160));
    await t.pumpAndSettle();
    expect(find.byType(ImagePickerModal), findsNothing);
    expect(submissions, isEmpty);
  });
}
