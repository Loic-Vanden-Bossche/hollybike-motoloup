import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/widgets/images/event_image_with_loader.dart';
import 'package:hollybike/image/thumbnail.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'The gallery displays the resized photo without loading the original',
    (tester) async {
      const url = 'https://demo.invalid/thumbnail';
      const original = CachedNetworkImageProvider(url, cacheKey: url);
      const thumbnail = ResizeImage(original, width: 512);
      final key = await thumbnail.obtainKey(ImageConfiguration.empty);
      await tester.runAsync(() async {
        final bytes = await rootBundle.load(
          'assets/images/placeholder_event_image_summer.jpg',
        );
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
          targetWidth: 512,
        );
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        imageCache.putIfAbsent(
          key,
          () => OneFrameImageStreamCompleter(
            Future.value(ImageInfo(image: image)),
          ),
        );
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(devicePixelRatio: 3),
            child: Center(
              child: SizedBox(
                width: 160,
                child: EventImageWithLoader(
                  image: EventImage(
                    id: 1,
                    key: url,
                    url: url,
                    width: 1600,
                    height: 1067,
                    size: 1,
                  ),
                  onTap: null,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 512);
      expect(imageCache.containsKey(original), isFalse);
    },
  );

  test('Gallery thumbnails use physical pixels and reuse nearby sizes', () {
    for (final width in [154.0, 164.0]) {
      expect(
        thumbnailWidth(
          width: 4032,
          height: 3024,
          box: Size(width, width * .75),
          pixelRatio: 3,
        ),
        512,
      );
    }
  });

  test('Wide photos cover the visible height without stretching', () {
    expect(
      thumbnailWidth(
        width: 4000,
        height: 2000,
        box: const Size(200, 150),
        pixelRatio: 2,
      ),
      640,
    );
  });

  test(
    'Caps long edges in either orientation and leaves small files alone',
    () {
      int? widthFor(int width, int height) => thumbnailWidth(
        width: width,
        height: height,
        box: const Size.square(244),
        pixelRatio: 3,
      );
      expect(widthFor(8192, 1024), 2048);
      expect(widthFor(1024, 8192), 256);
      expect(widthFor(300, 225), isNull);
      expect(widthFor(0, 0), 768);
    },
  );
}
