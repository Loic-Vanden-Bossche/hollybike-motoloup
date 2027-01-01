import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// Rendered, account-scoped thumbnails only. No raw tracks, URLs or profile
/// details in filenames. The OS may reclaim this directory under pressure.
class PreviewDisk {
  PreviewDisk({
    Future<Directory> Function()? directory,
    this.maxBytes = 48 * 1024 * 1024,
  }) : _directory = directory ?? getApplicationCacheDirectory;

  final Future<Directory> Function() _directory;
  final int maxBytes;
  Future<Directory>? _root;
  final _writes = <String, Future<void>>{};
  Future<void> _maintenance = Future.value();
  int? _bytes;
  static int _serial = 0;
  static const _side = 384;
  static const _fileLimit = 1024 * 1024;

  Future<File> _file(String key) async {
    final Directory root;
    try {
      root = await (_root ??= _directory());
    } catch (_) {
      // A transient path-provider failure must not disable later writes.
      _root = null;
      rethrow;
    }
    // Group a recording's color variants under the original opaque prefix.
    // They remain removable after a palette change or an app restart.
    final parts = key.split('@');
    final name = parts
        .map((part) => sha256.convert(utf8.encode(part)))
        .join('.');
    return File('${root.path}/route-previews-v1/$name.png');
  }

  Future<bool> contains(String key) async {
    try {
      await _writes[key];
      return await (await _file(key)).exists();
    } catch (_) {
      return false;
    }
  }

  /// The caller owns the returned image. A truncated or invalid entry is a
  /// miss and must not keep the application from requesting a fresh preview.
  Future<ui.Image?> read(String key) async {
    try {
      await _writes[key];
      final file = await _file(key);
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) return null;
      if (stat.size > _fileLimit || stat.size > maxBytes) {
        throw const FormatException();
      }
      final bytes = await file.readAsBytes();
      final png = ByteData.sublistView(bytes);
      // Check PNG signature, IHDR dimensions and IEND before asking the
      // native decoder to allocate pixels, even if the cache is damaged.
      if (bytes.length < 45 ||
          png.getUint32(0) != 0x89504e47 ||
          png.getUint32(4) != 0x0d0a1a0a ||
          png.getUint32(12) != 0x49484452 ||
          png.getUint32(16) > _side ||
          png.getUint32(20) > _side ||
          png.getUint32(bytes.length - 8) != 0x49454e44) {
        throw const FormatException();
      }
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      if (!_writes.containsKey(key)) await remove(key);
      return null;
    }
  }

  Future<void> remove(String key, {bool allPalettes = false}) async {
    try {
      if (!allPalettes) {
        await _writes[key];
        await (await _file(key)).delete();
        return;
      }
      await Future.wait([
        for (final entry in _writes.entries)
          if (entry.key == key || entry.key.startsWith('$key@')) entry.value,
      ]);
      final original = await _file(key);
      final prefix = original.path.substring(
        0,
        original.path.length - 'png'.length,
      );
      await for (final entry in original.parent.list(followLinks: false)) {
        if (entry is File &&
            entry.path.startsWith(prefix) &&
            entry.path.endsWith('.png')) {
          await entry.delete();
        }
      }
    } catch (_) {
      // A missing file or unavailable storage is already a cache miss.
    }
  }

  Future<void> write(String key, ui.Image image) => _writes.putIfAbsent(
    key,
    () => _save(key, image).whenComplete(() {
      _writes.remove(key);
    }),
  );

  Future<void> _save(String key, ui.Image image) async {
    File? temp;
    try {
      if (image.width > _side || image.height > _side) return;
      // Own a handle before yielding. The row can disappear immediately.
      final copy = image.clone();
      final ByteData? data;
      try {
        data = await copy.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        copy.dispose();
      }
      if (data == null || data.lengthInBytes > maxBytes) return;
      final file = await _file(key);
      await file.parent.create(recursive: true);
      temp = File('${file.path}.${_serial++}.part');
      await temp.writeAsBytes(Uint8List.sublistView(data));
      await temp.rename(file.path);
      temp = null;
      final added = data.lengthInBytes;
      _maintenance = _maintenance.then((_) => _trim(file, added));
      await _maintenance;
    } catch (_) {
      // The in-memory preview is still usable on a full or read-only disk.
      if (temp != null) {
        try {
          await temp.delete();
        } on FileSystemException {
          // The OS may have reclaimed this file.
        }
      }
    }
  }

  // Only scan after the first write and when the conservative byte estimate
  // reaches the budget. Reclaim a little extra to amortize future scans.
  Future<void> _trim(File latest, int added) async {
    if (_bytes != null) {
      _bytes = _bytes! + added;
      if (_bytes! <= maxBytes) return;
    }
    try {
      var total = 0;
      final files = <(File, FileStat)>[];
      final stale = DateTime.now().subtract(const Duration(hours: 1));
      await for (final entry in latest.parent.list(followLinks: false)) {
        if (entry is! File) continue;
        final stat = await entry.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        if (entry.path.endsWith('.png')) {
          files.add((entry, stat));
          total += stat.size;
        } else if (entry.path.endsWith('.part') &&
            stat.modified.isBefore(stale)) {
          await entry.delete();
        }
      }
      if (total > maxBytes) {
        files.sort((a, b) {
          final order = a.$2.modified.compareTo(b.$2.modified);
          if (order != 0 || a.$1.path == b.$1.path) return order;
          // Several writes can share the same millisecond.
          if (a.$1.path == latest.path) return 1;
          if (b.$1.path == latest.path) return -1;
          return 0;
        });
        for (final (file, stat) in files.take(files.length - 1)) {
          await file.delete();
          total -= stat.size;
          if (total <= maxBytes * .85) break;
        }
      }
      _bytes = total;
    } catch (_) {
      _bytes = null;
    }
  }
}
