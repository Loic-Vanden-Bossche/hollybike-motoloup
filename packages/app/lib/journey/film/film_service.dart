import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'film_path.dart';
import 'film_terrain.dart';
import 'ride_film.dart';

typedef Manifest = Map<String, dynamic>;

class FilmService {
  FilmService(this.client, this.session, this.event);
  final DioClient client;
  final SessionKey session;
  final int event;
  final _cancel = CancelToken();
  final _media = http.Client();

  Future<void> checkAccount() async {
    if (_cancel.isCancelled ||
        (await client.authPersistence?.currentSession)?.key != session) {
      throw StateError('Compte modifié');
    }
  }

  Future<Manifest> manifest([Map<String, bool>? consent]) async {
    await checkAccount();
    final result = await client.dio.request<Manifest>(
      '/events/$event/film',
      data: consent,
      cancelToken: _cancel,
      options: Options(
        method: consent == null ? 'GET' : 'PUT',
        extra: {AuthInterceptor.sessionKey: session},
      ),
    );
    await checkAccount();
    return result.data!;
  }

  Future<bool> current(RideFilm film) async =>
      film.revision.isNotEmpty &&
      (await manifest())['revision'] == film.revision;

  void close() {
    _cancel.cancel();
    _media.close();
  }

  Future<Uint8List> _download(String url) async {
    const timeout = Duration(seconds: 10);
    final uri = Uri.parse(url);
    if (_cancel.isCancelled ||
        (uri.scheme != 'https' &&
            uri.origin != Uri.parse(session.host).origin)) {
      throw const FormatException();
    }
    final r = await _media.send(http.Request('GET', uri)).timeout(timeout);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in r.stream.timeout(timeout)) {
      if (_cancel.isCancelled ||
          r.statusCode != 200 ||
          bytes.length + chunk.length > 16 * 1024 * 1024) {
        throw const FormatException();
      }
      bytes.add(chunk);
    }
    if (r.statusCode != 200 || bytes.isEmpty) throw const FormatException();
    return bytes.takeBytes();
  }

  Future<FilmTerrain?> _terrain(FilmPath path) async {
    final tiles = terrainTiles(path);
    if (tiles.isEmpty) return null;
    try {
      final data = <Tile, Uint8List>{};
      await Future.wait(
        tiles.map((t) async {
          data[t] = await _download(
            'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/${t.z}/${t.x}/${t.y}.png',
          );
        }),
      );
      return await compute(buildTerrain, (path, data));
    } catch (_) {
      return null;
    }
  }

  Future<RideFilm> prepare(Manifest data) async {
    var incomplete = false;
    final legs = <List<Sample>>[];
    final riders = <List<Sample>>[];
    final photos = <FilmShot>[];
    Future<void> lines(List urls, bool recorded) async {
      for (final url in urls) {
        if (_cancel.isCancelled) break;
        try {
          final raw = utf8.decode(await _download(url));
          final line = await compute(filmLine, (raw, recorded));
          if (line.isEmpty) throw const FormatException();
          (recorded ? riders : legs).add(line);
        } catch (_) {
          incomplete = true;
        }
      }
    }

    await Future.wait([
      lines(data['routes'], false),
      lines(data['tracks'], true),
    ]);
    await checkAccount();
    final path = FilmPath(legs, riders);
    final terrain = _terrain(path);
    final album = data['photos'] as List;
    // Sample the whole day rather than taking only the first camera burst.
    try {
      for (var i = 0; i < album.length && i < RideFilm.maxPhotos; i++) {
        if (_cancel.isCancelled) break;
        final p =
            album[album.length <= RideFilm.maxPhotos
                ? i
                : (i * (album.length - 1) / (RideFilm.maxPhotos - 1)).round()];
        try {
          final stop = p['lon'] == null || p['lat'] == null
              ? null
              : path.photoAt(world(p['lon'], p['lat']));
          final buffer = await ui.ImmutableBuffer.fromUint8List(
            await _download(p['url']),
          );
          final codec = await ui.instantiateImageCodecWithSize(
            buffer,
            getTargetSize: (w, h) => w >= h
                ? ui.TargetImageSize(width: w.clamp(1, 1080))
                : ui.TargetImageSize(height: h.clamp(1, 1280)),
          );
          try {
            photos.add((image: (await codec.getNextFrame()).image, stop: stop));
          } finally {
            codec.dispose();
          }
        } catch (_) {
          incomplete = true;
        }
      }
      photos.sort((a, b) => (a.stop ?? 2.0).compareTo(b.stop ?? 2.0));
      final relief = await terrain;
      await checkAccount();
      return RideFilm(
        revision: data['revision'],
        title: data['title'],
        date: DateFormat(
          'd MMMM y',
          'fr_FR',
        ).format(DateTime.fromMillisecondsSinceEpoch(data['start'])),
        credits: List<String>.from(data['credits']),
        participants: data['participants'],
        path: path,
        terrain: relief,
        shots: photos,
        incomplete: incomplete,
      );
    } catch (_) {
      for (final p in photos) {
        p.image.dispose();
      }
      rethrow;
    }
  }
}
