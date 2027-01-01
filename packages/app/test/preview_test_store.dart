import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/preview/preview_cache.dart';
import 'package:hollybike/journey/preview/preview_disk.dart';

/// Widget tests use a fake clock. Real file and codec round trips are exercised
/// separately in preview_disk_test.dart.
class TestPreviewStore extends Fake implements PreviewDisk {
  final images = <String, ui.Image>{};
  final reads = <String>[];
  int writes = 0;

  void seed(String key) {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xff57f4ce), ui.BlendMode.src);
    final picture = recorder.endRecording();
    images[key] = picture.toImageSync(100, 100);
    picture.dispose();
  }

  void install() {
    final original = PreviewCache.shared;
    PreviewCache.shared = PreviewCache(disk: this);
    addTearDown(() {
      TestWidgetsFlutterBinding.instance.handleMemoryPressure();
      PreviewCache.shared = original;
      for (final image in images.values) {
        image.dispose();
      }
    });
  }

  @override
  Future<bool> contains(String key) async => images.containsKey(key);

  @override
  Future<ui.Image?> read(String key) async {
    reads.add(key);
    return images[key]?.clone();
  }

  @override
  Future<void> write(String key, ui.Image image) async {
    writes++;
    images.remove(key)?.dispose();
    images[key] = image.clone();
  }

  @override
  Future<void> remove(String key, {bool allPalettes = false}) async {
    for (final stored in images.keys.toList()) {
      if (stored == key || allPalettes && stored.startsWith('$key@')) {
        images.remove(stored)?.dispose();
      }
    }
  }
}
