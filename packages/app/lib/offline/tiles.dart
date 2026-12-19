import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;
typedef Progress = void Function(String task, double fraction);
typedef Fetch = Future<Uint8List> Function(Uri url, int limit);

/// Keep authorization headers out of storage, tile and signed file requests.
class PublicFiles {
  final http.Client _http = http.Client();
  void close() => _http.close();

  Future<Uint8List> read(Uri url, int limit) async {
    if (url.scheme != 'https' || url.userInfo.isNotEmpty) {
      throw const FormatException('Lien non sécurisé');
    }
    final request = http.Request('GET', url)..followRedirects = false;
    request.headers['User-Agent'] = 'HollyBike-Android/1.0 (offline rides)';
    final response = await _http
        .send(request)
        .timeout(const Duration(seconds: 15));
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 15),
    )) {
      if (response.statusCode != 200 || buffer.length + chunk.length > limit) {
        throw const FormatException('Fichier indisponible ou trop volumineux');
      }
      buffer.add(chunk);
    }
    if (response.statusCode != 200 || buffer.isEmpty) {
      throw const FormatException();
    }
    return buffer.takeBytes();
  }
}

/// Follow the line in Web Mercator rather than downloading a rectangular region.
/// Interpolate sparse segments, including the seam at the antimeridian.
Set<String> corridor(List lines, int z) {
  final keys = <String>{};
  final n = 1 << z;
  final pad = z <= 9 ? .75 : .30;
  for (final List line in lines) {
    double? previousX, previousY;
    for (final List point in line) {
      final x = ((point[0] as num) + 180) * n / 360;
      final sin = math.sin((point[1] as num) * math.pi / 180);
      final y = (.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi)) * n;
      final dx = (x - (previousX ?? x) + n / 2) % n - n / 2;
      final dy = y - (previousY ?? y);
      final steps = math.max(1, (math.max(dx.abs(), dy.abs()) * 4).ceil());
      for (var i = 0; i < steps; i++) {
        final a = x - i * dx / steps, b = y - i * dy / steps;
        for (var u = (a - pad).floor(); u <= (a + pad).floor(); u++) {
          for (var v = (b - pad).floor(); v <= (b + pad).floor(); v++) {
            if (v >= 0 && v < n) keys.add('$z-${u % n}-$v');
          }
        }
        if (keys.length > 1000) return keys;
      }
      previousX = x;
      previousY = y;
    }
  }
  return keys;
}

const tileHost = 'tiles.openfreemap.org';
const _dem = 'https://s3.amazonaws.com/elevation-tiles-prod/terrarium';
const _maxBytes = 48000000;
final fileKey = RegExp(r'^(?:[vr]-\d{1,2}-\d{1,5}-\d{1,5}|f-[br]-[0-9]{1,5})$');

class TilePack {
  final Fetch fetch;
  final Directory target;
  final Progress report;
  TilePack(this.fetch, this.target, this.report);

  Future<Json> save(List lines) async {
    final planned = <String, String>{};
    final definition = await fetch(Uri.https(tileHost, '/planet'), 300000);
    final raw = jsonDecode(utf8.decode(definition))['tiles'][0] as String;
    if (!RegExp(
      r'^https://tiles\.openfreemap\.org/planet/[\w.-]+/\{z\}/\{x\}/\{y\}\.pbf$',
    ).hasMatch(raw)) {
      throw const FormatException('Source cartographique inattendue');
    }
    for (final bold in [false, true]) {
      for (final start in [0, 256, 768, 8192]) {
        final font = bold ? 'Bold' : 'Regular';
        planned['f-${bold ? 'b' : 'r'}-$start'] =
            'https://$tileHost/fonts/Noto%20Sans%20$font/$start-${start + 255}.pbf';
      }
    }
    final totals = <int, int>{};
    for (var z = 7; z <= 12; z++) {
      final level = corridor(lines, z);
      if (level.length > 1000 ||
          planned.length + level.length * (z <= 11 ? 2 : 1) > 1400) {
        break;
      }
      for (final tile in level) {
        final key = tile.replaceAll('-', '/');
        planned['v-$tile'] = raw.replaceFirst('{z}/{x}/{y}', key);
        if (z <= 11) planned['r-$tile'] = '$_dem/$key.png';
      }
      totals[z] = level.length;
    }
    if (totals.isEmpty) throw const FormatException('Itinéraire trop étendu');
    final jobs = planned.entries.toList();
    final saved = <String, int>{};
    var cursor = 0, done = 0, used = definition.length;
    // Three concurrent requests, under the provider limits. Reserve the full
    // response allowance before starting a request, including in-flight jobs.
    var reserved = 0;
    Future<void> worker() async {
      while (cursor < jobs.length) {
        const limit = 2000000;
        if (used + reserved + limit > _maxBytes) return;
        final job = jobs[cursor++];
        reserved += limit;
        Uint8List? bytes;
        try {
          bytes = await fetch(Uri.parse(job.value), limit);
        } catch (_) {
          used += limit;
        } finally {
          reserved -= limit;
        }
        if (bytes != null) {
          used += bytes.length;
          final raster = job.key.startsWith('r-');
          if (bytes.length > 8 &&
              (raster ? bytes[0] == 137 && bytes[1] == 80 : bytes[0] != 60)) {
            await File('${target.path}/${job.key}').writeAsBytes(bytes);
            saved[job.key] = bytes.length;
          }
        }
        report(
          'Carte et relief · ${++done} / ${jobs.length}',
          .30 + .68 * done / jobs.length,
        );
      }
    }

    await Future.wait(List.generate(3, (_) => worker()));
    int lastFull(String layer) {
      var last = 0;
      for (final entry in totals.entries) {
        if (layer == 'r' && entry.key > 11) break;
        if (saved.keys
                .where((s) => s.startsWith('$layer-${entry.key}-'))
                .length !=
            entry.value) {
          break;
        }
        last = entry.key;
      }
      return last;
    }

    return {
      'files': saved,
      'vector': lastFull('v'),
      'terrain': lastFull('r'),
      'labels': saved.containsKey('f-r-0') && saved.containsKey('f-b-0'),
    };
  }
}
