import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/image/services/image_api.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'film_map.dart';
import 'film_path.dart';
import 'film_terrain.dart';
import 'ride_film.dart';

typedef Manifest = Map<String, dynamic>;

bool filmAccessDenied(Object error) =>
    error is DioException &&
    const {403, 404}.contains(error.response?.statusCode);

class FilmService {
  FilmService(this.client, this.session, this.event, {this.club});
  final Association? club;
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

  Future<Manifest> manifest() async {
    await checkAccount();
    final result = await client.dio.get<Manifest>(
      '/events/$event/film',
      cancelToken: _cancel,
      options: Options(extra: {AuthInterceptor.sessionKey: session}),
    );
    await checkAccount();
    return result.data!;
  }

  Future<EventCallerParticipation?> participant() async {
    await checkAccount();
    final Response<Manifest> response;
    try {
      response = await client.dio.get<Manifest>(
        '/events/$event/details',
        cancelToken: _cancel,
        options: Options(
          extra: {AuthInterceptor.sessionKey: session},
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
    } on DioException catch (error) {
      if (filmAccessDenied(error)) return null;
      rethrow;
    }
    await checkAccount();
    final details = EventDetails.fromJson(response.data!);
    if (details.event.id != event ||
        details.event.status != EventStatusState.finished) {
      return null;
    }
    return details.callerParticipation;
  }

  ImageRepository photoImports(Downloader downloader) => ImageRepository(
    imageApi: ImageApi(
      client: client,
      downloader: downloader,
      session: session,
      cancelToken: _cancel,
    ),
  );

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

  Future<ui.Image> _image(String url, {int? maxSide}) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(await _download(url));
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) => w >= h
          ? ui.TargetImageSize(width: w.clamp(1, maxSide ?? 1280))
          : ui.TargetImageSize(height: h.clamp(1, maxSide ?? 1440)),
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  // Bounded loading preserves roster order even when media are missing.
  Future<List<T?>> _load<T, S extends Object>(
    List<S?> items,
    Future<T> Function(S) read,
  ) async {
    var next = 0;
    final result = List<T?>.filled(items.length, null);
    Future<void> worker() async {
      while (next < items.length && !_cancel.isCancelled) {
        final i = next++;
        final item = items[i];
        if (item == null) continue;
        try {
          result[i] = await read(item);
        } catch (_) {
          // A broken avatar gets initials. A broken recording gets no pin.
        }
      }
    }

    await Future.wait(List.generate(3, (_) => worker()));
    return result;
  }

  Future<RideFilm> prepare(Manifest data) async {
    var incomplete = false;
    final legs = <List<Sample>>[];
    final stages = <String>[];
    final riders = <List<Sample>>[];
    final owners = <int?>[];
    final photos = <FilmShot>[];
    final names = List<String>.from(data['credits']);
    final routes = data['routes'] as List;
    final tracks = data['tracks'] as List;
    final lines = await _load<List<Sample>, (int, String)>(
      <String>[...routes, ...tracks].indexed.toList(),
      (entry) async {
        final raw = utf8.decode(await _download(entry.$2));
        final line = await compute(filmLine, (raw, entry.$1 >= routes.length));
        if (line.isEmpty) throw const FormatException();
        return line;
      },
    );
    await checkAccount();
    for (final (i, line) in lines.indexed) {
      if (line == null) {
        incomplete = true;
      } else if (i < routes.length) {
        legs.add(line);
        stages.add(data['stages']?[i] ?? 'Étape ${i + 1}');
      } else {
        riders.add(line);
        owners.add(data['trackOwners']?[i - routes.length]);
      }
    }
    final path = FilmPath(legs, riders);
    final terrain = _terrain(path);
    final map = loadFilmMap(path, _download);
    final album = data['photos'] as List;
    final selected = album.length <= RideFilm.maxPhotos
        ? album
        : List.generate(
            RideFilm.maxPhotos,
            (i) =>
                album[(i * (album.length - 1) / (RideFilm.maxPhotos - 1))
                    .round()],
          );
    // The cover fills the intro. A bubble is at most 352 pixels wide in
    // the MP4, so the ten album photos need only a small decode buffer.
    final identity = club;
    final logo = identity?.logo(true, compact: true);
    final cover = data['cover'] as String? ?? identity?.eventCover;
    final images = await _load<ui.Image, (String, int?)>([
      cover == null ? null : (cover, null),
      for (final p in selected)
        p['url'] == null ? null : (p['url'] as String, 448),
      if (logo != null) (logo, 192),
    ], (entry) => _image(entry.$1, maxSide: entry.$2));
    final avatars = await _load<ui.Image, String>(
      List<String?>.from(data['avatars'] ?? []),
      (url) => _image(url, maxSide: 112),
    );
    try {
      for (final (i, p) in selected.indexed) {
        final image = images[i + 1];
        if (image == null) {
          incomplete = true;
          continue;
        }
        final lon = p['lon'];
        final lat = p['lat'];
        final pin =
            lon is num && lat is num && lon.abs() <= 180 && lat.abs() <= 85
            ? path.photoPin(world(lon, lat))
            : null;
        photos.add(FilmShot(image: image, pin: pin, owner: p['owner'] as int?));
      }
      photos.sort((a, b) => (a.stop ?? 2.0).compareTo(b.stop ?? 2.0));
      final relief = await terrain;
      final streets = await map;
      await checkAccount();
      FilmBrand? brand;
      if (identity != null) {
        // Titles sit on the dark overlays. The map uses a light background.
        final night = identity.night.isEmpty
            ? null
            : HollyTheme.forClub(ui.Brightness.dark, identity).colorScheme;
        final day = identity.day.isEmpty
            ? null
            : HollyTheme.forClub(ui.Brightness.light, identity).colorScheme;
        brand = (
          name: identity.name,
          tagline: identity.tagline,
          logo: logo == null ? null : images.last,
          accent: night?.secondary,
          action: night?.copper,
          route: day?.secondary,
          marker: day?.copper,
        );
      }
      return RideFilm(
        brand: brand,
        revision: data['revision'],
        title: data['title'],
        date: DateFormat(
          'd MMMM y',
          'fr_FR',
        ).format(DateTime.fromMillisecondsSinceEpoch(data['start'])),
        credits: names,
        cover: images.first,
        avatars: avatars,
        stages: stages,
        trackOwners: owners,
        participants: data['participants'],
        path: path,
        map: streets,
        terrain: relief,
        shots: photos,
        incomplete: incomplete,
      );
    } catch (_) {
      for (final image in [...images, ...avatars]) {
        image?.dispose();
      }
      rethrow;
    }
  }
}
