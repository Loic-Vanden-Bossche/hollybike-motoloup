import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/widgets/map/event_map_controls.dart';
import 'package:hollybike/event/widgets/map/event_map_photo_carousel.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

Future<List<GeolocatedEventImage>> _photos(WidgetTester tester) async {
  final photos = <GeolocatedEventImage>[];
  await tester.runAsync(() async {
    final bytes = await rootBundle.load(
      'assets/images/placeholder_event_image_summer.jpg',
    );
    final codec = await ui.instantiateImageCodec(
      bytes.buffer.asUint8List(),
      targetWidth: 320,
    );
    for (var i = 0; i < 8; i++) {
      final image = (await codec.getNextFrame()).image;
      final url = 'https://demo.invalid/step/$i';
      imageCache.putIfAbsent(
        CachedNetworkImageProvider(url, cacheKey: url),
        () =>
            OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image))),
      );
      photos.add(
        GeolocatedEventImage(
          id: i,
          key: url,
          url: url,
          width: image.width,
          height: image.height,
          takenDateTime: DateTime(2026, 12, 16),
          position: const Position(
            latitude: 45.7,
            longitude: 5.89,
            altitude: null,
            placeName: 'Belvédère du mont du Chat',
            placeType: 'station',
            cityName: null,
            countryName: null,
            countyName: null,
            stateName: null,
          ),
        ),
      );
    }
    codec.dispose();
  });
  return photos;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  for (final (width, height, scale, dark) in [
    (378, 668, 1.0, true),
    (378, 668, 1.0, false),
    (286, 430, 2.0, true),
    (660, 225, 1.5, false),
    (500, 177, 2.0, true),
  ]) {
    final mode = dark ? 'nuit' : 'jour';
    testWidgets('Carte · $width × $height · $mode · texte ×$scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), height.toDouble());
      addTearDown(tester.view.reset);
      final images = await _photos(tester);
      final key = GlobalKey();
      int? selected;
      var replay = 0, theme = 0, recenter = 0, requests = 0;
      final backgrounds = Platform.environment['HB_MAP_BACKGROUNDS'];
      Future<ui.Image?> background(String name) async {
        if (backgrounds == null) return null;
        final image = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(
            File('$backgrounds/fond-$name.png').readAsBytesSync(),
          );
          final frame = await codec.getNextFrame();
          codec.dispose();
          return frame.image;
        });
        if (image != null) addTearDown(image.dispose);
        return image;
      }

      final map = await background(mode);
      final detail = dark && width == 378 ? await background('photo') : map;
      Future<void> render(bool fullscreen, {bool empty = false}) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: dark ? HollyTheme.dark : HollyTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: scale == 2,
                  padding: const EdgeInsets.only(top: 58, bottom: 40),
                ),
                child: child!,
              ),
              home: Scaffold(
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (map != null)
                      RawImage(
                        image: fullscreen ? detail : map,
                        fit: BoxFit.cover,
                      ),
                    EventMapControls(
                      images: empty ? const [] : images,
                      isMapFullscreen: fullscreen,
                      onRequestFullscreen: () => requests++,
                      onSelectPhoto: (photo) => selected = photo?.id,
                      onReplay: () => replay++,
                      onToggleTheme: () => theme++,
                      onRecenter: () => recenter++,
                      fuel: const FuelButton(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await render(false);
      final play = find.widgetWithText(TextButton, 'Relire');
      final fuel = find.byTooltip('Pause essence');
      final sun = find.byTooltip(
        dark ? 'Passer en mode clair' : 'Passer en mode sombre',
      );
      final sources = find.byTooltip('Sources de la carte');
      final center = find.byTooltip('Recentrer la carte');
      final photo = find.ancestor(
        of: find.byIcon(Icons.photo_library_rounded),
        matching: find.byType(TextButton),
      );
      final credits = find.textContaining('OpenFreeMap');
      final top = tester.getRect(play);
      final bottom = tester.getRect(center);
      if (width >= 500) {
        expect(top.top, bottom.top);
        expect(
          tester.getRect(sun).right,
          lessThan(tester.getRect(sources).left),
        );
      } else {
        expect(top.left, tester.getRect(sources).left);
        expect(tester.getRect(sun).right, bottom.right);
      }
      expect(top.left, width - bottom.right);
      for (final target in [play, fuel, sun, sources, photo, center]) {
        final rect = tester.getRect(target);
        expect(rect.height, 48);
        expect(
          rect.top,
          target == play || target == fuel || target == sun
              ? top.top
              : bottom.top,
        );
      }
      expect(tester.getRect(credits).top, greaterThan(bottom.bottom));
      expect(tester.getRect(fuel).left, greaterThan(top.right));
      expect(tester.getRect(sun).left, greaterThan(tester.getRect(fuel).right));
      await capture(tester, key, 'carte-$width-$mode');
      await tester.tap(play);
      await tester.tap(sun);
      expect((replay, theme), (1, 1));
      await tester.tap(photo);
      expect(requests, 1);
      expect(selected, isNull);
      await render(true);
      expect(selected, 0);
      expect(tester.getRect(center), bottom);
      final cards = tester.getRect(find.byType(EventMapPhotoCarousel));
      expect(cards.top, greaterThan(top.bottom));
      expect(
        cards.bottom,
        lessThan(width >= 500 ? tester.getRect(credits).top : bottom.top),
      );
      await capture(tester, key, 'galerie-$width-$mode');
      await tester.drag(
        find.byType(PageView),
        Offset(
          -cards.width *
              tester
                  .widget<PageView>(find.byType(PageView))
                  .controller!
                  .viewportFraction *
              .8,
          0,
        ),
      );
      await tester.pumpAndSettle();
      expect(selected, 1);
      await tester.tap(center);
      await tester.pumpAndSettle();
      expect(recenter, 1);
      expect(selected, isNull);
      expect(find.byType(PageView), findsNothing);
      await tester.tap(photo);
      await tester.pumpAndSettle();
      expect(selected, 1);
      await tester.tap(photo);
      await tester.pumpAndSettle();
      expect(selected, isNull);
      await tester.tap(sources);
      await tester.pumpAndSettle();
      await capture(tester, key, 'sources-$width-$mode');
      final creditsList = find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('© contributeurs OpenStreetMap'),
        80,
        scrollable: creditsList,
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byTooltip('Fermer'),
        -80,
        scrollable: creditsList,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
      await render(true, empty: true);
      expect(photo, findsNothing);
      expect(tester.getRect(center), bottom);
    });
  }
}
