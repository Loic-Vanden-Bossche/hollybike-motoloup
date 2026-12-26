import 'dart:convert';

import 'package:http/http.dart' as http;

/// Manifest only. No account, itinerary, or device coordinates leave the app
/// here. The renderer requests only visible XYZ tiles from the fixed host.
class RadarTimeline {
  RadarTimeline._(this._paths, this._now, {this.fromCache = false})
    : times = List.unmodifiable(_paths.keys);

  final Map<int, String> _paths;
  final DateTime Function() _now;
  final List<int> times;
  final bool fromCache;
  int get latest => times.last;
  int get _age => _now().millisecondsSinceEpoch ~/ 1000 - latest;
  bool get stale => fromCache || _age > 20 * 60 || _age < -120;
  bool get expired => _age > 45 * 60 || _age < -120;
  String pathFor(int time) => _paths[time]!;

  static final _valid = RegExp(r'^/v2/radar/[A-Za-z0-9_-]{1,64}$');

  factory RadarTimeline.parse(Object? payload, {DateTime Function()? clock}) {
    final now = clock ?? DateTime.now;
    final at = now().millisecondsSinceEpoch ~/ 1000;
    final paths = <int, String>{};
    if (payload case {
      'host': 'https://tilecache.rainviewer.com',
      'radar': {'past': final List frames},
    }) {
      for (final frame in frames) {
        if (frame case {'time': final int time, 'path': final String path}) {
          if (time <= at + 120 &&
              time >= at - 3 * 3600 &&
              _valid.hasMatch(path)) {
            paths[time] = path;
          }
        }
      }
    }
    if (paths.isEmpty) throw const FormatException('Radar indisponible.');
    final sorted = paths.keys.toList()..sort();
    final radar = RadarTimeline._({
      for (final t in sorted)
        if (t >= sorted.last - 7200) t: paths[t]!,
    }, now);
    if (radar.expired) throw const FormatException('Images radar expirées.');
    return radar;
  }
}

class RadarService {
  factory RadarService({http.Client? client, DateTime Function()? clock}) =>
      client == null && clock == null
      ? _shared
      : RadarService._(client, clock ?? DateTime.now);
  RadarService._(this._client, this._now);

  static final _shared = RadarService._(null, DateTime.now);
  static final _url = Uri.https(
    'api.rainviewer.com',
    '/public/weather-maps.json',
  );
  final http.Client? _client;
  final DateTime Function() _now;
  RadarTimeline? _last;
  DateTime? _received;
  Future<RadarTimeline>? _pending;

  Future<RadarTimeline> load({bool refresh = false}) {
    final current = _last;
    if (_pending != null) return _pending!;
    if (!refresh && current != null && !current.stale) {
      final age = _now().difference(_received!);
      if (!age.isNegative && age < const Duration(minutes: 4)) {
        return Future.value(current);
      }
    }
    return _pending = _fetch().whenComplete(() => _pending = null);
  }

  Future<RadarTimeline> _fetch() async {
    final client = _client ?? http.Client();
    final prior = _last;
    try {
      final response = await client
          .get(_url)
          .timeout(const Duration(seconds: 9));
      if (response.statusCode != 200 || response.bodyBytes.length > 65536) {
        throw const FormatException('Radar indisponible.');
      }
      final fresh = RadarTimeline.parse(
        jsonDecode(utf8.decode(response.bodyBytes)),
        clock: _now,
      );
      if (prior != null && !prior.expired && fresh.latest < prior.latest) {
        throw const FormatException('Bulletin en retard.');
      }
      _received = _now();
      return _last = fresh;
    } catch (_) {
      if (prior != null && !prior.expired) {
        return _last = RadarTimeline._(prior._paths, _now, fromCache: true);
      }
      rethrow;
    } finally {
      if (_client == null) client.close();
    }
  }
}
