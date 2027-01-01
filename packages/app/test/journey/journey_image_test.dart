import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/widgets/journey/journey_modal.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/journey/widgets/journey_image.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final sourceDark in [false, true]) {
    testWidgets(
      'Une seule vignette $sourceDark garde le tracé et l’arrivée du club',
      (t) async {
        final url = 'https://demo.invalid/club-$sourceDark';
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawColor(
          Color(sourceDark ? 0xff55e1c3 : 0xff00695f),
          BlendMode.src,
        );
        canvas.drawRect(
          const Rect.fromLTWH(50, 0, 50, 60),
          Paint()..color = Color(sourceDark ? 0xffff965a : 0xffb04416),
        );
        final picture = recorder.endRecording();
        final image = picture.toImageSync(100, 60);
        picture.dispose();
        imageCache.putIfAbsent(
          CachedNetworkImageProvider(url),
          () => OneFrameImageStreamCompleter(
            Future.value(ImageInfo(image: image)),
          ),
        );
        final key = GlobalKey();
        for (final mode in Brightness.values) {
          final theme = HollyTheme.club(mode, {
            'accent': '#a558cf',
            'action': '#e57494',
          });
          await t.pumpWidget(
            MaterialApp(
              theme: theme,
              themeAnimationDuration: Duration.zero,
              home: Center(
                child: RepaintBoundary(
                  key: key,
                  child: SizedBox(
                    width: 100,
                    height: 60,
                    child: JourneyImage(
                      imageUrl: sourceDark ? url : null,
                      lightImageUrl: sourceDark ? null : url,
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          final layer =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final pixels = await t.runAsync(() async {
            final result = await layer.toImage();
            final data = await result.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            result.dispose();
            return data!;
          });
          for (final (x, ink) in [
            (25, theme.colorScheme.secondary),
            (75, theme.colorScheme.copper),
          ]) {
            final offset = (30 * 100 + x) * 4;
            expect(pixels!.getUint8(offset), closeTo(255 * ink.r, 2));
            expect(pixels.getUint8(offset + 1), closeTo(255 * ink.g, 2));
            expect(pixels.getUint8(offset + 2), closeTo(255 * ink.b, 2));
          }
        }
      },
    );
  }

  testWidgets('The journey sheet keeps the full route and both endpoints', (
    tester,
  ) async {
    const url = 'https://demo.invalid/preview';
    const key = 'j/1/map-v3-demo';
    const lightUrl = 'https://demo.invalid/preview-light';
    const start = Position(
      latitude: 48.89,
      longitude: 2.24,
      altitude: null,
      placeName: null,
      placeType: 'unknown',
      cityName: 'Courbevoie, Quartier Gambetta',
      countryName: 'France',
      countyName: 'Hauts-de-Seine',
      stateName: null,
    );
    final end = start.copyWith(
      cityName: 'Conflans-Sainte-Honorine, Chennevières',
      countyName: 'Yvelines',
    );
    final journey = MinimalJourney(
      id: 1,
      file: null,
      start: start,
      end: end,
      destination: end,
      totalDistance: 26000,
      minElevation: 23,
      maxElevation: 63,
      totalElevationGain: 143,
      totalElevationLoss: 133,
      previewImage: url,
      previewImageLight: lightUrl,
      previewImageKey: key,
    );

    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xff18323b), BlendMode.src);
    final image = recorder.endRecording().toImageSync(1000, 600);
    imageCache.putIfAbsent(
      const CachedNetworkImageProvider(url, cacheKey: key),
      () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image))),
    );
    imageCache.putIfAbsent(
      const CachedNetworkImageProvider(lightUrl, cacheKey: '$key-light'),
      () => OneFrameImageStreamCompleter(
        Future.value(ImageInfo(image: image.clone())),
      ),
    );
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final theme in [HollyTheme.light, HollyTheme.dark, HollyTheme.light]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 620),
              textScaler: TextScaler.linear(1.4),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: JourneyModal(
                journey: journey,
                stepId: 1,
                onViewOnMap: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final size = tester.getSize(find.byType(JourneyImage));
      expect(size.aspectRatio, closeTo(5 / 3, 0.001));
      final thumbnail = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(thumbnail.fit, BoxFit.contain);
      final light = theme.brightness == Brightness.light;
      expect(thumbnail.imageUrl, light ? lightUrl : url);
      expect(thumbnail.cacheKey, light ? '$key-light' : key);
      expect(thumbnail.fadeInDuration, Duration.zero);
      expect(find.bySemanticsLabel('Départ'), findsOneWidget);
      expect(find.bySemanticsLabel('Arrivée'), findsOneWidget);
    }
  });

  testWidgets('Light theme still displays a legacy preview', (tester) async {
    const url = 'https://demo.invalid/legacy';
    const key = 'j/1/map-v2-old';
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xff18323b), BlendMode.src);
    final image = recorder.endRecording().toImageSync(100, 60);
    imageCache.putIfAbsent(
      const CachedNetworkImageProvider(url, cacheKey: key),
      () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image))),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: const JourneyImage(imageUrl: url, imageKey: key),
      ),
    );
    await tester.pumpAndSettle();
    final thumbnail = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(thumbnail.imageUrl, url);
    expect(thumbnail.cacheKey, key);
  });

  testWidgets('A missing preview never fabricates a route', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: JourneyImage(imageUrl: '  ')),
      ),
    );
    expect(find.text('Aperçu indisponible'), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });
}
