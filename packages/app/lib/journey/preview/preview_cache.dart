import 'dart:convert';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';

import 'preview_disk.dart';

/// Each caller owns its handle. Eviction never invalidates an on-screen image.
class PreviewMemory<K extends Object> with WidgetsBindingObserver {
  final _images = <K, ui.Image>{};
  int _pixels = 0;

  bool contains(K key) => _images.containsKey(key);

  ui.Image? read(K key) {
    final hit = _images.remove(key);
    if (hit == null) return null;
    _images[key] = hit;
    return hit.clone();
  }

  void save(K key, ui.Image image) {
    if (contains(key)) return;
    if (_images.isEmpty) WidgetsBinding.instance.addObserver(this);
    _images[key] = image.clone();
    _pixels += image.width * image.height;
    // At most 8 MiB of RGBA pixels, even on high-density phones.
    while (_images.length > 32 || _pixels > 2 * 1024 * 1024) {
      remove(_images.keys.first);
    }
  }

  void removeWhere(bool Function(K key) matches) {
    for (final key in _images.keys.where(matches).toList()) {
      remove(key);
    }
  }

  void remove(K key) {
    final image = _images.remove(key);
    if (image == null) return;
    _pixels -= image.width * image.height;
    image.dispose();
    if (_images.isEmpty) WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didHaveMemoryPressure() => clear();

  void clear() {
    if (_images.isEmpty) return;
    WidgetsBinding.instance.removeObserver(this);
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    _pixels = 0;
  }
}

/// One square thumbnail per saved recording and palette. Row sizes vary a
/// little between the profile and picker. They can reuse the same bitmap.
class PreviewCache {
  static PreviewCache shared = PreviewCache();
  final PreviewDisk _disk;
  final _memory = PreviewMemory<String>();

  PreviewCache({PreviewDisk? disk}) : _disk = disk ?? PreviewDisk();

  static String identity(List<Object?> parts) =>
      sha256.convert(utf8.encode(jsonEncode(parts))).toString();

  static String key(String id, bool day, [String? palette]) {
    final base = 'map-v1-$id-${day ? 'day' : 'night'}';
    return palette == null ? base : '$base@$palette';
  }

  ui.Image? peek(String key) => _memory.read(key);

  Future<bool> contains(String key) async =>
      _memory.contains(key) || await _disk.contains(key);

  Future<ui.Image?> restore(String key, {bool Function()? wanted}) async {
    final hit = peek(key);
    if (hit != null) return hit;
    final image = await _disk.read(key);
    if (image != null && (wanted == null || wanted())) _memory.save(key, image);
    return image;
  }

  Future<void> save(String key, ui.Image image) {
    _memory.save(key, image);
    return _disk.write(key, image);
  }

  Future<void> forget(String id) async {
    for (final day in [true, false]) {
      final variant = key(id, day);
      _memory.removeWhere((k) => k == variant || k.startsWith('$variant@'));
      await _disk.remove(variant, allPalettes: true);
    }
  }
}
