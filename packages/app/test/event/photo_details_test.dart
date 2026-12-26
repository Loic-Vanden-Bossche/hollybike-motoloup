import 'dart:ui' as ui;

import 'package:auto_route/auto_route.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_image_details_bloc.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:hollybike/image/type/event_image_details.dart';
import 'package:hollybike/image/widgets/image_gallery/image_details/photo_location_map.dart';
import 'package:hollybike/image/widgets/image_gallery/image_gallery_bottom_modal.dart';
import 'package:hollybike/image/widgets/image_gallery/image_gallery_page_view.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_view/photo_view.dart';

import 'visual_helpers.dart';

final _ride = MinimalEvent.empty().copyWith(
  id: 9,
  name: 'Les balcons du lac d’Annecy',
  status: EventStatusState.finished,
  startDate: DateTime(2026, 9, 12, 9, 30),
);

class _Router extends Fake implements StackRouter {
  PageRouteInfo? last;

  @override
  Future<T?> push<T extends Object?>(
    PageRouteInfo route, {
    OnNavigationFailure? onFailure,
  }) async {
    last = route;
    return null;
  }
}

class _Rides extends Fake implements EventRepository {
  @override
  Future<EventDetails> currentOrFetchEventDetails(int id) async =>
      EventDetails.empty().copyWith(
        event: EventDetails.empty().event.copyWith(
          id: id,
          status: _ride.status,
        ),
        journeySteps: [
          EventJourneyStep.fromJson({
            'id': 8,
            'journey_id': 9,
            'position': 1,
            'is_current': false,
            'journey': {'id': 9, 'file': 'https://demo.invalid/step'},
          }),
        ],
      );
}

class _Images extends Fake implements ImageRepository {
  final ids = <int>[];
  final downloads = <int>[];
  final deletions = <int>[];
  bool fail = false;

  @override
  Future<EventImageDetails> getImageDetails(int imageId) async {
    ids.add(imageId);
    if (fail) throw Exception();
    return EventImageDetails(
      isOwner: imageId == 2,
      owner: MinimalUser.empty().copyWith(id: 5, username: 'Camille'),
      event: _ride,
      takenDateTime: imageId == 2 ? null : DateTime(2026, 9, 12, 14, 38),
      uploadDateTime: DateTime(2026, 9, 12, 19, 20),
      position: imageId == 2
          ? null
          : Position.fromJson({
              'latitude': 45.8081,
              'longitude': 6.2445,
              'altitude': 1150.0,
              'place_type': 'mountain_pass',
              'place_name': 'Col de la Forclaz',
              'city_name': 'Talloires-Montmin',
              'county_name': 'Haute-Savoie',
            }),
    );
  }

  @override
  Future<void> downloadImage(String imageUrl, int imgId) async {
    downloads.add(imgId);
    if (fail) throw Exception();
  }

  @override
  Future<void> deleteImage(int imageId) async {
    deletions.add(imageId);
    if (fail) throw Exception();
  }
}

Future<GlobalKey> _open(
  WidgetTester tester,
  _Images repo, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool light = false,
  _Router? router,
  int index = 0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  final images = [
    for (final id in [1, 2])
      EventImage(
        id: id,
        key: 'photo-$id',
        url: 'https://demo.invalid/details/$id',
        width: 4032,
        height: 3024,
        size: 3368000,
      ),
  ];
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: RepositoryProvider<EventRepository>.value(
        value: _Rides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: light ? HollyTheme.light : HollyTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              viewPadding: const EdgeInsets.symmetric(vertical: 24),
              padding: const EdgeInsets.symmetric(vertical: 24),
              disableAnimations: scale > 1,
            ),
            child: StackRouterScope(
              controller: router ?? _Router(),
              stateHash: 0,
              child: child!,
            ),
          ),
          home: const Scaffold(),
        ),
      ),
    ),
  );
  final context = tester.element(find.byType(Scaffold));
  final navigator = Navigator.of(context);
  await tester.runAsync(() async {
    await Future.wait([
      precacheImage(_ride.imageProvider, context),
      precacheImage(
        const AssetImage('assets/images/placeholder_profile_picture.jpg'),
        context,
      ),
    ]);
    final data = await rootBundle.load(
      'assets/images/placeholder_event_image_summer.jpg',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: 720,
    );
    for (final photo in images) {
      final bitmap = (await codec.getNextFrame()).image;
      imageCache.putIfAbsent(
        CachedNetworkImageProvider(photo.url, cacheKey: photo.key),
        () => OneFrameImageStreamCompleter(
          Future.value(ImageInfo(image: bitmap)),
        ),
      );
    }
    codec.dispose();
  });
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider(
        create: (_) => EventImageDetailsBloc(imageRepository: repo),
        child: ImageGalleryPageView(
          imageIndex: index,
          images: images,
          onLoadNextPage: () {},
          onImageDeleted: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(repo.ids, isEmpty);
  await tester.tap(find.byTooltip('Détails de la photo'));
  await tester.pumpAndSettle();
  return key;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  for (final (name, size, scale) in [
    ('nuit', const Size(390, 844), 1.0),
    ('jour', const Size(360, 780), 1.0),
    ('compact', const Size(320, 640), 2.0),
    ('paysage', const Size(740, 330), 1.0),
  ]) {
    testWidgets('Fiche photo · $name', (tester) async {
      final images = _Images();
      final key = await _open(
        tester,
        images,
        size: size,
        scale: scale,
        light: name == 'jour',
      );
      expect(images.ids, [1]);
      expect(find.text('Prise le 12 sept. 2026 à 14:38'), findsOneWidget);
      expect(find.text('Ajoutée le 12 sept. 2026 à 19:20'), findsOneWidget);
      expect(find.text('4032 × 3024 px'), findsOneWidget);
      expect(find.text('3,2 Mo'), findsOneWidget);
      expect(find.text('Col de la Forclaz'), findsOneWidget);
      expect(find.text('Revivre ce passage en 3D'), findsOneWidget);
      expect(find.byType(PhotoLocationMap), findsNothing);
      expect(find.text('Supprimer'), findsNothing);
      final photo = find.byType(PhotoView).first;
      expect(tester.getSize(photo).height, greaterThan(size.height * .12));
      final panel = tester.getRect(find.byType(ImageGalleryBottomModal));
      expect(tester.getRect(photo).overlaps(panel), isFalse);
      if (size.width > size.height) {
        expect(panel.left, greaterThan(0));
        expect(tester.getSize(photo).height, greaterThan(200));
      }
      await capture(tester, key, 'details-$name');
      await tester.ensureVisible(find.text('Télécharger'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Télécharger'));
      await tester.pumpAndSettle();
      expect(images.downloads, [1]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Détails de la photo'), findsOneWidget);
      await tester.tap(find.byTooltip('Détails de la photo'));
      await tester.pumpAndSettle();
      expect(images.ids, [1]);
      await tester.tapAt(tester.getCenter(photo));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Détails de la photo'), findsOneWidget);
    });
  }

  testWidgets('Le profil, la sortie et les droits suivent la photo affichée', (
    tester,
  ) async {
    final repo = _Images();
    final router = _Router();
    await _open(tester, repo, router: router);
    await tester.tap(find.text('Camille'));
    await tester.pumpAndSettle();
    expect((router.last as ProfileRoute).args!.urlId, '5');
    await tester.tap(find.text(_ride.name));
    await tester.pumpAndSettle();
    expect((router.last as EventDetailsRoute).args!.event!.id, _ride.id);
    await tester.tap(find.byTooltip('Fermer les détails'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(repo.ids, [1]);
    await tester.drag(find.byType(PageView), const Offset(0, -315));
    await tester.pumpAndSettle();
    expect(repo.ids, [1, 2]);
    expect(find.byTooltip('Signaler cette photo'), findsNothing);
    expect(find.text('Supprimer').hitTestable(), findsOneWidget);
    expect(find.text('Col de la Forclaz'), findsNothing);
  });

  testWidgets('Erreur, nouvel essai, puis photo personnelle sans métadonnées', (
    tester,
  ) async {
    final repo = _Images()..fail = true;
    final key = await _open(tester, repo, index: 1, light: true);
    expect(find.text('Supprimer'), findsNothing);
    expect(find.byTooltip('Signaler cette photo'), findsNothing);
    expect(find.text('Partager'), findsOneWidget);
    repo.fail = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(repo.ids, [2, 2]);
    expect(find.textContaining('Ajoutée le'), findsOneWidget);
    expect(find.textContaining('Prise le'), findsNothing);
    expect(find.text('Voir sur la carte'), findsNothing);
    expect(find.text('Revivre ce passage en 3D'), findsNothing);
    await capture(tester, key, 'details-proprietaire');
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(repo.deletions, isEmpty);
    repo.fail = true;
    await tester.tap(find.text('Télécharger'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Téléchargement impossible'), findsOneWidget);
    expect(find.text('Camille (vous)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer').last);
    await tester.pumpAndSettle();
    expect(repo.deletions, [2]);
    expect(find.textContaining('Suppression impossible'), findsOneWidget);
  });

  testWidgets('Les coordonnées de la photo restent accessibles sans carte', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final repo = _Images();
    await _open(tester, repo);
    await tester.tap(find.text('Voir sur la carte'));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoLocationMap), findsOneWidget);
    expect(find.text('45.808100, 6.244500'), findsOneWidget);
    expect(find.text('Carte indisponible'), findsOneWidget);
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.tap(find.byTooltip('Copier les coordonnées'));
    await tester.pumpAndSettle();
    expect(copied, '45.8081, 6.2445');
    expect(find.text('Coordonnées copiées'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Voir sur la carte').hitTestable(), findsOneWidget);
    expect(repo.ids, [1]);
  });
}
