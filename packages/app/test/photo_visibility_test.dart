import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_my_images_bloc.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/widgets/images/event_image_picker_modal.dart';
import 'package:hollybike/event/widgets/images/event_images_visibility_dialog.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

class _Images extends Fake implements ImageRepository {
  final calls = <String>[];
  bool failVisibility = false;
  bool failUpload = false;

  @override
  Future<void> updateImagesVisibility(int eventId, bool isPublic) async {
    calls.add('audience $eventId $isPublic');
    if (failVisibility) throw StateError('Offline');
  }

  @override
  Future<void> uploadEventImages(
    int eventId,
    List<File> images, {
    required bool shareLocation,
  }) async {
    calls.add('upload $eventId ${images.length} $shareLocation');
    if (failUpload) throw StateError('Offline');
  }
}

class _Events extends Fake implements EventRepository {
  final visibility = ValueNotifier<bool?>(false);

  @override
  void onImagesVisibilityUpdated(bool isPublic, int eventId) {
    visibility.value = isPublic;
  }
}

void main() {
  late _Images images;
  late _Events events;
  final photo = File('assets/images/placeholder_event_image_spring.jpg')
      .absolute;

  setUp(() {
    images = _Images();
    events = _Events();
    addTearDown(events.visibility.dispose);
  });

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t, {bool album = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        home: BlocProvider(
          create: (_) => EventMyImagesBloc(
            eventId: 7,
            imageRepository: images,
            eventRepository: events,
          ),
          child: const Scaffold(),
        ),
      ),
    );
    final context = t.element(find.byType(Scaffold));
    final bloc = context.read<EventMyImagesBloc>();
    if (album) {
      showEventImagesVisibilityDialog(
        context,
        isImagesPublic: events.visibility.value!,
        eventId: 7,
      );
      await t.pumpAndSettle();
      return;
    }
    await t.runAsync(
      () => precacheImage(
        photoPreviewProvider(photo, PhotoPurpose.memories),
        context,
      ),
    );
    if (!context.mounted) throw StateError('Écran démonté');
    showPhotoSheet<void>(
      context,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: ValueListenableBuilder(
          valueListenable: events.visibility,
          builder: (_, visibility, _) => EventImagePickerModal(
            isImagesPublic: visibility,
            picker: (_) async => [photo],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('Galerie'));
  }

  testWidgets('Annuler le choix ne modifie aucune photo existante', (t) async {
    await open(t);
    await tap(t, find.text('Tout le club'));
    await tap(t, find.byTooltip('Fermer'));
    expect(images.calls, isEmpty);
    expect(events.visibility.value, isFalse);
  });

  testWidgets('Les préférences conservées ne déclenchent pas de mise à jour', (
    t,
  ) async {
    await open(t);
    await tap(t, find.text('Ajouter 1 photo'));
    expect(images.calls, ['upload 7 1 true']);
    expect(events.visibility.value, isFalse);
    expect(find.byType(EventImagePickerModal), findsNothing);
  });

  testWidgets(
    'Un refus de visibilité bloque l’envoi et préserve la sélection',
    (t) async {
      events.visibility.value = true;
      images.failVisibility = true;
      await open(t);
      await tap(t, find.text('Inscrits uniquement'));
      await tap(t, find.byType(Checkbox));
      expect(images.calls, isEmpty);
      await tap(t, find.text('Ajouter 1 photo'));
      expect(images.calls, ['audience 7 false']);
      expect(events.visibility.value, isTrue);
      expect(find.textContaining('Aucune photo envoyée'), findsOneWidget);
      images.failVisibility = false;
      await tap(t, find.text('Ajouter 1 photo'));
      expect(images.calls, [
        'audience 7 false',
        'audience 7 false',
        'upload 7 1 false',
      ]);
      expect(events.visibility.value, isFalse);
      expect(find.byType(EventImagePickerModal), findsNothing);
    },
  );

  testWidgets(
    'L’album reste réservé aux inscrits jusqu’à la réussite de tout l’envoi',
    (t) async {
      images.failUpload = true;
      await open(t);
      await tap(t, find.text('Tout le club'));
      await tap(t, find.text('Ajouter 1 photo'));
      expect(images.calls, ['upload 7 1 true']);
      expect(events.visibility.value, isFalse);
      expect(find.textContaining('reste réservé aux inscrits'), findsOneWidget);
      images.failUpload = false;
      await tap(t, find.text('Ajouter 1 photo'));
      expect(images.calls, [
        'upload 7 1 true',
        'upload 7 1 true',
        'audience 7 true',
      ]);
      expect(events.visibility.value, isTrue);
    },
  );

  testWidgets(
    'Un partage non confirmé après import ne redemande pas le fichier',
    (t) async {
      images.failVisibility = true;
      await open(t);
      await tap(t, find.text('Tout le club'));
      await tap(t, find.text('Ajouter 1 photo'));
      expect(images.calls, ['upload 7 1 true', 'audience 7 true']);
      expect(events.visibility.value, isFalse);
      expect(find.byType(EventImagePickerModal), findsNothing);
      expect(find.textContaining('Partage non confirmé'), findsOneWidget);
    },
  );

  testWidgets(
    'Après une erreur sur l’album, on peut rétablir son choix initial',
    (t) async {
      images.failVisibility = true;
      await open(t, album: true);
      await tap(t, find.text('Tout le club'));
      expect(images.calls, isEmpty);
      await tap(t, find.text('Enregistrer'));
      expect(events.visibility.value, isFalse);
      expect(find.textContaining('Visibilité non confirmée'), findsOneWidget);
      images.failVisibility = false;
      await tap(t, find.text('Inscrits uniquement'));
      await tap(t, find.text('Enregistrer'));
      expect(images.calls, ['audience 7 true', 'audience 7 false']);
      expect(find.byType(EventImagesVisibilityDialog), findsNothing);
    },
  );
}
