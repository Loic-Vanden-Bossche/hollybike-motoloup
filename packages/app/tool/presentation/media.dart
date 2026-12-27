import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const library =
    '../../marketing/output/club/20261227-022140-cartes/media/galibier-20261227-022140';

/// Inject local campaign images into the normal Flutter ImageCache. No request.
Future<void> cacheCampaign(
  WidgetTester t,
  ImageProvider provider,
  String filename, {
  int width = 1024,
}) async {
  await t.runAsync(() async {
    final bytes = File('$library/$filename').readAsBytesSync();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: width);
    final photo = (await codec.getNextFrame()).image;
    codec.dispose();
    final cacheKey = await provider.obtainKey(ImageConfiguration.empty);
    imageCache.putIfAbsent(
      cacheKey,
      () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: photo))),
    );
  });
}
