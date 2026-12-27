// flutter test --no-pub --dart-define=FILM_FULL=true tool/studio/preview_film_test.dart -r expanded
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/film/film_map.dart';
import 'package:hollybike/journey/film/film_painter.dart';
import 'package:hollybike/journey/film/film_path.dart';
import 'package:hollybike/journey/film/film_terrain.dart';
import 'package:hollybike/journey/film/ride_film.dart';

import 'pass.dart';

const _data = 'tool/studio/data';
const _cache = '../../marketing/.cache/film-galibier';
const _full = bool.fromEnvironment('FILM_FULL');

Future<ui.Image> _decode(String key, int width) async {
  final bytes = await File('$_data/$key.jpg').readAsBytes();
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: width,
    allowUpscaling: false,
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<FilmTerrain> _relief(FilmPath path) async {
  final data = <Tile, Uint8List>{};
  await Directory(_cache).create(recursive: true);
  await Future.wait(
    terrainTiles(path).map((t) async {
      final file = File('$_cache/${t.z}-${t.x}-${t.y}.png');
      if (!await file.exists()) {
        final result = await Process.run('curl', [
          '-fsSL',
          '--retry',
          '2',
          '--max-time',
          '30',
          'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/${t.z}/${t.x}/${t.y}.png',
        ], stdoutEncoding: null);
        if (result.exitCode != 0) {
          throw StateError('Mapzen $t: ${result.stderr}');
        }
        final bytes = result.stdout as Uint8List;
        expect(bytes.take(4), [137, 80, 78, 71]);
        await file.writeAsBytes(bytes);
      }
      data[t] = await file.readAsBytes();
    }),
  );
  expect(data, isNotEmpty);
  return buildTerrain((path, data));
}

Future<RideFilm> _prepare() async {
  await (FontLoader(
    'Inter',
  )..addFont(rootBundle.load('fonts/Inter-Variable.ttf'))).load();
  final pass = Pass(await File('$_data/galibier.json').readAsString());
  final raw = jsonEncode({
    'type': 'LineString',
    'coordinates': pass.coordinates,
  });
  final path = FilmPath(
    [filmLine((raw, false))],
    [for (final (i, _) in riders.indexed) filmLine((pass.recording(i), true))],
  );
  expect(path.riders.every((r) => r.length >= 2), isTrue);
  final terrain = await _relief(path);
  final map = await loadFilmMap(path, (url) async {
    final uri = Uri.parse(url);
    final binary = uri.path.endsWith('.pbf');
    final cached = File('$_cache/${uri.pathSegments.join('-')}');
    if (binary && await cached.exists()) return cached.readAsBytes();
    final result = await Process.run('curl', [
      '-fsSL',
      '--compressed',
      '--retry',
      '2',
      '--max-time',
      '20',
      url,
    ], stdoutEncoding: null);
    if (result.exitCode != 0) throw StateError('OpenFreeMap ${result.stderr}');
    final bytes = result.stdout as Uint8List;
    if (binary) await cached.writeAsBytes(bytes);
    return bytes;
  });
  expect(map?.roads, isNotEmpty);
  for (final district in map!.districts) {
    stdout.writeln(
      '${district.buildings.length} bâtiments, ${district.roads.length} rues',
    );
    expect(district.buildings, isNotEmpty);
    expect(district.roads, isNotEmpty);
  }
  final photos = [
    for (final (i, item) in pass.album.indexed)
      FilmShot(
        image: await _decode(item.key, 448),
        owner: [2, 1, 3, 4][i],
        pin: path.photoPin(
          world(item.position.longitude, item.position.latitude),
        )!,
      ),
  ]..sort((a, b) => a.stop!.compareTo(b.stop!));
  return RideFilm(
    revision: 'studio-galibier',
    title: title,
    date: '18 juillet 2026',
    credits: riders,
    participants: riders.length,
    cover: await _decode('alpages', 1280),
    avatars: [
      for (final (i, _) in riders.indexed) await _decode('rider$i', 112),
    ],
    trackOwners: [for (final (i, _) in riders.indexed) i],
    stages: const ['Bourg-d’Oisans – Valloire'],
    path: path,
    map: map,
    terrain: terrain,
    shots: photos,
  );
}

Future<void> _encode(RideFilm film) async {
  const fps = RideFilm.fps;
  final output = File(
    _full
        ? '../../marketing/output/film-souvenir/galibier.mp4'
        : '$_cache/essai.mp4',
  );
  await output.parent.create(recursive: true);
  final frames = _full ? film.seconds * fps : film.seconds;
  final encoder = await Process.start('ffmpeg', [
    '-nostdin',
    '-hide_banner',
    '-loglevel',
    'error',
    '-y',
    '-f',
    'rawvideo',
    '-pix_fmt',
    'rgba',
    '-s',
    '720x1280',
    '-framerate',
    '$fps',
    '-i',
    'pipe:0',
    '-an',
    '-c:v',
    'libx264',
    '-preset',
    'fast',
    '-crf',
    '15',
    '-pix_fmt',
    'yuv420p',
    '-movflags',
    '+faststart',
    output.path,
  ]);
  final errors = encoder.stderr.transform(utf8.decoder).join();
  final drain = encoder.stdout.drain<void>();
  stdout.writeln(
    'Film ${film.seconds}s, ${film.path.riders.length} pilotes, ${film.shots.length} photos, $frames images',
  );
  try {
    for (var i = 0; i < frames; i++) {
      final seconds = _full ? i / fps : i + .5;
      final image = await FilmPainter(film, seconds).frame();
      try {
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        expect(data.lengthInBytes, 720 * 1280 * 4);
        encoder.stdin.add(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        await encoder.stdin.flush();
      } finally {
        image.dispose();
      }
      if ((i + 1) % (fps * 5) == 0) stdout.writeln('${i + 1}/$frames');
    }
  } finally {
    await encoder.stdin.close();
    await drain;
    expect(await encoder.exitCode, 0, reason: await errors);
  }
  expect(await output.length(), greaterThan(1000));
  stdout.writeln(output.absolute.path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Rendu natif du film du Galibier', () async {
    final film = await _prepare();
    try {
      expect(film.departure, greaterThan(0));
      expect(film.arrival, greaterThan(0));
      await _encode(film);
    } finally {
      film.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 30)));
}
