import 'dart:typed_data';
import 'dart:ui' show Brightness, Color, PlatformDispatcher;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

/// The Firebase engine has no widget tree. It only needs six opaque colors
/// from the authenticated profile, never a logo, a name or an image URL.
class NoticeBadge {
  final String kind;
  final Color color;
  final ByteArrayAndroidBitmap icon;
  const NoticeBadge(this.kind, this.color, this.icon);

  static String _key(String scope) => 'appearance.notice.$scope';

  static Future<void> save(
    String scope,
    List<int>? inks, {
    SharedPreferencesAsync? storage,
  }) async {
    try {
      final prefs = storage ?? SharedPreferencesAsync();
      final key = _key(scope);
      if (inks == null) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, inks.map((c) => c.toRadixString(16)).join());
      }
    } catch (_) {
      // Optional appearance must never change notification registration.
    }
  }

  static Future<NoticeBadge?> load(
    String scope,
    String kind, {
    SharedPreferencesAsync? storage,
    Brightness? brightness,
  }) async {
    if (!const {
      'changes',
      'club',
      'registration',
      'offer',
      'day',
      'hour',
      'weather',
      'recap',
    }.contains(kind)) {
      return null;
    }
    try {
      final raw = await (storage ?? SharedPreferencesAsync()).getString(
        _key(scope),
      );
      if (raw == null || !RegExp(r'^(ff[0-9a-f]{6}){6}$').hasMatch(raw)) {
        return null;
      }
      final night =
          (brightness ?? PlatformDispatcher.instance.platformBrightness) ==
          Brightness.dark;
      final start = night ? 24 : 0;
      int ink(int offset) => int.parse(
        raw.substring(start + offset, start + offset + 8),
        radix: 16,
      );
      final urgent = kind == 'hour' || kind == 'weather' || kind == 'offer';
      final color = ink(urgent ? 8 : 0);
      final data = await rootBundle.load(
        'android/app/src/main/res/drawable-nodpi/hb_notice_$kind.png',
      );
      final bytes = await compute(_tint, (
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        ink(16),
        color,
      ));
      return NoticeBadge(kind, Color(color), ByteArrayAndroidBitmap(bytes));
    } catch (_) {
      // The bundled Android resource remains available without Flutter assets.
      return null;
    }
  }

  // The original badge has a dark outline and a bright symbol. Preserve
  // transparency and detail. Only static art and two inks enter the worker.
  static Uint8List _tint((Uint8List, int, int) input) {
    final (png, low, high) = input;
    final image = img.decodePng(png)!;
    for (final p in image) {
      if (p.a == 0) continue;
      final t = ((.2126 * p.r + .7152 * p.g + .0722 * p.b - 32) / 176).clamp(
        0,
        1,
      );
      int channel(int shift) {
        final a = (low >> shift) & 255;
        return (a + (((high >> shift) & 255) - a) * t).round();
      }

      p.setRgb(channel(16), channel(8), channel(0));
    }
    return img.encodePng(image, level: 1);
  }
}
