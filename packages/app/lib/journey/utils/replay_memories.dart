import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart';
import 'package:hollybike/event/services/participation/event_participation_api.dart';
import 'package:hollybike/event/types/participation/event_participation.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:http/http.dart' as http;

import 'replay_track.dart';

UserJourney? recordedJourney(EventParticipation rider, int? stepId) {
  if (stepId == null) return rider.journey;
  for (final step in rider.stepJourneys) {
    if (step.stepId == stepId) return step.journey;
  }
  return rider.journey?.stepId == stepId ? rider.journey : null;
}

/// Project photos onto route segments, using the capture time to disambiguate
/// crossings and out-and-back stretches. Distant shots stay in the album.
Map<int, double> photoStops((String, List<GeolocatedEventImage>) input) {
  final (raw, photos) = input;
  final track = jsonDecode(raw);
  final points = track['points'] as List;
  final times = track['times'] as List?;
  final stops = <int, double>{};
  if (points.length < 2) return stops;
  for (final photo in photos) {
    final lat = photo.position.latitude;
    final lon = photo.position.longitude;
    final stamp = photo.takenDateTime?.millisecondsSinceEpoch;
    final xScale = 111320 * math.cos(lat * math.pi / 180);
    var best = double.infinity;
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1] as List;
      final b = points[i] as List;
      final x = (a[0] - lon) * xScale;
      final y = (a[1] - lat) * 111320;
      final dx = (b[0] - a[0]) * xScale;
      final dy = (b[1] - a[1]) * 111320;
      final length2 = dx * dx + dy * dy;
      if (length2 == 0) continue;
      final t = (-(x * dx + y * dy) / length2).clamp(0.0, 1.0);
      final distance2 = math.pow(x + t * dx, 2) + math.pow(y + t * dy, 2);
      if (distance2 > 350 * 350) continue;
      var score = distance2.toDouble();
      if (stamp != null &&
          times != null &&
          stamp >= times.first &&
          stamp <= times.last) {
        final when = times[i - 1] + t * (times[i] - times[i - 1]);
        score += math.pow(math.min(120.0, (stamp - when).abs() / 1000), 2);
      }
      if (score < best) {
        best = score;
        stops[photo.id] = (a[2] + t * (b[2] - a[2])) / points.last[2];
      }
    }
  }
  return stops;
}

/// One instance per replay. Only opaque media IDs go to the local document.
/// No signed URLs, GPS metadata from JPEGs or live locations cross the bridge.
class ReplayMemories {
  ReplayMemories({
    required this.eventId,
    required this.stepId,
    required this.journeyId,
    required this.images,
    required this.participations,
    required this.client,
    required this.send,
  });

  final int eventId;
  final int? stepId;
  final int? journeyId;
  final ImageRepository images;
  final EventParticipationsApi participations;
  final http.Client client;
  final Future<void> Function(Map<String, Object?>) send;
  final _media = <String, String>{};
  final _pending = <String>{};
  final _loading = <String>{};
  bool _closed = false;

  void dispose() {
    _closed = true;
    _pending.clear();
    _media.clear();
  }

  Future<void> load(String track) async {
    await Future.wait([_photos(track), _group()]);
    if (!_closed) await send({'loaded': true});
  }

  Future<void> _photos(String track) async {
    final album = <int, String>{};
    var stops = <int, double>{};
    try {
      final geo = await images.fetchGeolocatedEventImages(eventId);
      if (_closed) return;
      for (final p in geo) {
        album[p.id] = p.url;
      }
      if (geo.isNotEmpty) stops = await compute(photoStops, (track, geo));
    } catch (_) {
      // The public album still works without geolocation.
    }
    try {
      for (var page = 0; !_closed; page++) {
        final result = await images.imageApi.getEventImages(eventId, page, 50);
        for (final p in result.items) {
          album[p.id] = p.url;
        }
        if (result.items.isEmpty || page + 1 >= result.totalPages) break;
      }
    } catch (_) {
      // Preserve pages already received.
    }
    if (_closed || album.isEmpty) return;
    for (final p in album.entries) {
      _media['p${p.key}'] = p.value;
    }
    await send({
      'photos': [
        for (final id in album.keys) {'key': 'p$id', 'stop': stops[id]},
      ],
    });
  }

  Future<void> _group() async {
    final riders = <int, EventParticipation>{};
    try {
      for (var page = 0; !_closed; page++) {
        final result = await participations.getParticipations(
          eventId,
          page,
          30,
        );
        for (final rider in result.items) {
          riders[rider.user.id] = rider;
        }
        if (result.items.isEmpty || page + 1 >= result.totalPages) break;
      }
    } catch (_) {
      // A missed page or an inaccessible group must not interrupt playback.
    }
    if (_closed || riders.isEmpty) return;
    final initialTracks = <String>[];
    final people = <Map<String, Object?>>[];
    for (final rider in riders.values) {
      final user = rider.user;
      final file = recordedJourney(rider, stepId);
      final main = file != null && file.id == journeyId;
      final hasTrack = file != null && !main;
      final preload = hasTrack && initialTracks.length < 6;
      if (hasTrack) {
        final key = 't${user.id}';
        _media[key] = file.file;
        if (preload) initialTracks.add(key);
      }
      final avatar = user.profilePicture;
      if (avatar != null) _media['a${user.id}'] = avatar;
      people.add({
        'id': user.id,
        'name': user.username,
        'main': main,
        'avatar': avatar != null,
        'loading': preload,
        'deferred': hasTrack && !preload,
      });
    }
    await send({'people': people});
    // Two transfers at most, including media selected during a download.
    // Extra tracks are fetched only if the rider is selected in the roster.
    _pending.addAll(initialTracks.reversed);
    await Future.wait([_drain(), _drain()]);
  }

  static List<List<num>> _parseTrack(Uint8List bytes) =>
      prepareCompanion(utf8.decode(bytes));

  Future<Uint8List> _download(String url) async {
    const limit = 16 * 1024 * 1024;
    const timeout = Duration(seconds: 12);
    final response = await client
        .send(http.Request('GET', Uri.parse(url)))
        .timeout(timeout);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(timeout)) {
      if (_closed ||
          response.statusCode != 200 ||
          bytes.length + chunk.length > limit) {
        throw const FormatException('Média indisponible');
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  void request(String key) {
    if (_closed || !_media.containsKey(key) || _loading.contains(key)) return;
    _pending.add(key);
    unawaited(_drain());
  }

  Future<void> _drain() async {
    while (!_closed && _pending.isNotEmpty && _loading.length < 2) {
      final key = _pending.last;
      _pending.remove(key);
      _loading.add(key);
      final track = key.startsWith('t');
      String? image;
      var path = <List<num>>[];
      try {
        final bytes = await _download(_media[key]!);
        if (_closed) return;
        if (track) {
          path = await compute(_parseTrack, bytes);
        } else {
          image = base64Encode(
            await resizeJpeg(bytes, key.startsWith('a') ? 88 : 1080),
          );
        }
      } catch (_) {
        // Keep the roster, allow photo retries and fall back to initials.
      } finally {
        _loading.remove(key);
      }
      if (_closed) return;
      if (track) {
        _media.remove(key);
        await send({'id': int.parse(key.substring(1)), 'path': path});
      } else {
        await send({'key': key, 'image': image});
      }
    }
  }
}
