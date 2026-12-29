import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hollybike/event/trip/trip.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:http/http.dart' as http;

/// Only the timetable and the public track are needed, never the rider's GPS.
class RouteWeather {
  RouteWeather(this.client);
  final http.Client client;

  static List<MinimalJourney> stages(EventDetails details) {
    final steps = [...details.journeySteps]
      ..sort((a, b) => a.position.compareTo(b.position));
    return steps.isEmpty
        ? [?details.currentJourney]
        : steps.map((step) => step.journey).toList();
  }

  static bool available(EventDetails details) {
    final rides = stages(details);
    return rides.isNotEmpty &&
        rides.every((j) => j.file?.trim().isNotEmpty == true);
  }

  Future<Map<String, dynamic>> load(EventDetails details) async {
    final plan = await itinerary(details);
    await forecast(plan);
    return plan;
  }

  Future<Map<String, dynamic>> itinerary(
    EventDetails details, {
    bool navigation = false,
  }) async {
    final rides = stages(details);
    if (!available(details)) throw const FormatException('Tracé absent');
    final tracks = <Map<String, dynamic>>[];
    for (final ride in rides) {
      tracks.add(await _track(ride));
    }

    return timetable(details, tracks, navigation: navigation);
  }

  Future<Map<String, dynamic>> _track(MinimalJourney ride) async {
    final file = Uri.parse(ride.file ?? '');
    if (!{'https', 'http'}.contains(file.scheme) || file.host.isEmpty) {
      throw const FormatException('Adresse du tracé invalide');
    }
    final response = await client
        .get(file)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw const FormatException('Tracé indisponible');
    }
    try {
      return await compute(_readTrack, response.bodyBytes);
    } on FormatException {
      throw const FormatException('Le tracé de cette étape est incomplet.');
    }
  }

  /// The radar can draw individual stages even when another GPX is missing.
  Future<List> radarLine(MinimalJourney ride) async {
    final track = await _track(ride);
    return [
      for (final p in track['points']) [p[0], p[1]],
    ];
  }

  /// Reuse the exact same start time and stage selection as Mon voyage.
  /// Stages without a day remain visible as an explicit estimate.
  static List<({EventDetails details, bool estimated})> days(
    EventDetails details,
    TripPlan? plan,
  ) {
    final days = [...?plan?.days]..sort((a, b) => a.start.compareTo(b.start));
    final choices = <({EventDetails details, bool estimated})>[];
    final assigned = <int>{};
    for (final day in days) {
      if (!day.within(details.event)) continue;
      final item = day.forDay(details);
      if (item.journeySteps.isEmpty) continue;
      assigned.addAll(day.steps);
      choices.add((details: item, estimated: false));
    }
    final missing = details.journeySteps
        .where((s) => !assigned.contains(s.id))
        .toList();
    if (missing.isNotEmpty || choices.isEmpty) {
      choices.add((
        details: details.copyWith(
          event: details.event.copyWith(endDate: null),
          journeySteps: missing,
          currentJourney:
              missing.firstOrNull?.journey ?? details.currentJourney,
        ),
        estimated: true,
      ));
    }
    return choices;
  }

  Future<void> forecast(Map<String, dynamic> plan) async {
    final stops = plan['stops'] as List<Map<String, dynamic>>;
    final first = DateTime.fromMillisecondsSinceEpoch(
      plan['start'] * 1000,
      isUtc: true,
    );
    final last = first.add(Duration(seconds: plan['duration'] as int));
    final now = DateTime.now().toUtc();
    // Request just the UTC days needed, including both edges of the comparison.
    final start = first.subtract(const Duration(hours: 3));
    final end = last.add(const Duration(hours: 3));
    if (start.isBefore(now.subtract(const Duration(days: 6))) ||
        end.isAfter(now.add(const Duration(days: 15)))) {
      throw const FormatException('Période hors prévisions');
    }
    for (var i = 0; i < stops.length; i += 24) {
      final batch = stops.sublist(i, math.min(i + 24, stops.length));
      final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        for (final (name, index) in [('latitude', 1), ('longitude', 0)])
          name: batch
              .map((s) => (s['point'][index] as num).toStringAsFixed(3))
              .join(','),
        'hourly': 'temperature_2m,weather_code,precipitation_probability,precipitation,wind_speed_10m,wind_gusts_10m,is_day',
        'timeformat': 'unixtime',
        'timezone': 'UTC',
        'start_date': start.toIso8601String().substring(0, 10),
        'end_date': end.toIso8601String().substring(0, 10),
      });
      // A separate public HTTP client keeps HollyBike credentials out of forecasts.
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 14));
      if (response.statusCode != 200) {
        throw const FormatException('Prévisions indisponibles');
      }
      final dynamic decoded;
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        throw const FormatException('Réponse météo illisible.');
      }
      final rows = decoded is List ? decoded : [decoded];
      if (rows.length != batch.length) {
        throw const FormatException('Prévisions incomplètes');
      }
      for (var index = 0; index < rows.length; index++) {
        batch[index]['hours'] = rows[index]?['hourly'] ?? {};
      }
    }
    if (!stops.any(
      (s) =>
          s['hours']['temperature_2m'] is List &&
          (s['hours']['temperature_2m'] as List).whereType<num>().isNotEmpty,
    )) {
      throw const FormatException('Aucune prévision disponible');
    }
  }

  // The forecast is already interactive. Resolve only unnamed intermediate
  // points in metropolitan France, sequentially, without GPS or account data.
  Stream<(int, String)> places(Map<String, dynamic> plan) async* {
    final stops = plan['stops'] as List<Map<String, dynamic>>;
    for (final (i, stop) in stops.indexed) {
      if (stop['name'] != null) continue;
      final point = stop['point'] as List;
      final lon = point[0] as num, lat = point[1] as num;
      if (lon < -5.3 || lon > 9.7 || lat < 41.3 || lat > 51.2) continue;
      try {
        final response = await client
            .get(
              Uri.https('geo.api.gouv.fr', '/communes', {
                'lat': lat.toStringAsFixed(3),
                'lon': lon.toStringAsFixed(3),
                'fields': 'nom',
              }),
            )
            .timeout(const Duration(seconds: 3));
        if (response.statusCode != 200) return;
        final localities = jsonDecode(utf8.decode(response.bodyBytes));
        if (localities is List && localities.isNotEmpty) {
          final name = localities.first['nom'];
          if (name is String && name.trim().isNotEmpty) yield (i, name.trim());
        }
      } catch (_) {
        return;
      }
    }
  }

  static Map<String, dynamic> _readTrack(Uint8List bytes) {
    final raw =
        jsonDecode(prepareReplay(utf8.decode(bytes))) as Map<String, dynamic>;
    raw.remove('metrics');
    return raw;
  }

  static String? _label(Position? position) {
    for (final name in [position?.placeName, position?.cityName]) {
      if (name != null && name.trim().isNotEmpty) return name.trim();
    }
    return null;
  }

  /// Tracks have independent origins. Never draw or time a straight line
  /// between the end of one GPX and the beginning of the next one.
  static Map<String, dynamic> timetable(
    EventDetails details,
    List<Map<String, dynamic>> tracks, {
    bool navigation = false,
  }) {
    final ordered = [...details.journeySteps]
      ..sort((a, b) => a.position.compareTo(b.position));
    tracks = [
      for (final (i, track) in tracks.indexed)
        {
          ...track,
          'activity':
              ordered.elementAtOrNull(i)?.activity ?? details.event.activity,
          'schedule': stageSchedule(
            track['schedule'],
            ordered.elementAtOrNull(i)?.pauses,
          ),
        },
    ];
    final event = details.event;
    return _plan(
      tracks,
      stages(details),
      event.name,
      event.startDate,
      dayCount(event) > 1 &&
              event.endDate!.difference(event.startDate).inHours >= 12
          ? 0
          : event.endDate?.difference(event.startDate).inSeconds ?? 0,
      navigation,
    );
  }

  static Map<String, dynamic> singleTrack(
    Map<String, dynamic> track,
    String title,
    DateTime start,
    int seconds,
  ) => _plan([track], [null], title, start, seconds, true);

  static Map<String, dynamic> _plan(
    List<Map<String, dynamic>> tracks,
    List<MinimalJourney?> rides,
    String title,
    DateTime start,
    int planned,
    bool navigation,
  ) {
    final lines = <List>[];
    final stops = <Map<String, dynamic>>[];
    final lengths = [
      for (final t in tracks) (t['points'].last[2] as num).toDouble(),
    ];
    final total = lengths.reduce((a, b) => a + b);
    bool realistic(double meters, num seconds) =>
        seconds > 0 &&
        meters * 3.6 / seconds >= 4 &&
        meters * 3.6 / seconds <= 140;
    final cycling = tracks.any((t) => (t['activity'] ?? 'moto') != 'moto');
    final roadbook = tracks.any((t) => t['schedule'] != null);
    final durations = tracks.map(stageSeconds).toList();
    final timed =
        !roadbook &&
        tracks.asMap().entries.every((entry) {
          final times = entry.value['times'] as List?;
          return times != null &&
              times.length == entry.value['points'].length &&
              realistic(lengths[entry.key], (times.last - times.first) / 1000);
        });
    final recorded = timed
        ? tracks.fold<double>(
            0,
            (sum, t) => sum + (t['times'].last - t['times'].first) / 1000,
          )
        : 0.0;
    final usePlanned = !roadbook && realistic(total, planned);
    final duration = roadbook
        ? durations.reduce((a, b) => a + b)
        : math.max(
            60,
            usePlanned
                ? planned
                : timed
                ? recorded.round()
                : cycling
                ? durations.reduce((a, b) => a + b)
                : (total * 3.6 / 50).round(),
          );
    var distance = 0.0;
    var elapsed = 0.0;

    for (var i = 0; i < tracks.length; i++) {
      final ride = rides[i];
      final line = tracks[i]['points'] as List;
      final times = timed ? tracks[i]['times'] as List : null;
      final length = lengths[i];
      final count = (length / math.max(15000, total / 16)).ceil().clamp(
        tracks.length == 1 && length >= 5000 ? 3 : 1,
        16,
      );
      final samples = <double, String?>{
        for (var j = 1; j < count; j++) length * j / count: null,
        0: _label(ride?.start) ?? (i == 0 ? 'Départ' : 'Étape ${i + 1}'),
        length:
            _label(ride?.end) ??
            (i + 1 == rides.length ? 'Arrivée' : 'Fin de l’étape ${i + 1}'),
      };
      final destination = ride?.destination;
      if (destination != null && _label(destination) != null) {
        double nearest = 1500, at = 0;
        for (final p in line) {
          final dx =
              (p[0] - destination.longitude) *
              111195 *
              math.cos(destination.latitude * math.pi / 180);
          final dy = (p[1] - destination.latitude) * 111195;
          final d = math.sqrt(dx * dx + dy * dy);
          if (d < nearest) {
            nearest = d;
            at = p[2].toDouble();
          }
        }
        if (at > 1000 && length - at > 1000) {
          samples.removeWhere(
            (m, label) => label == null && (m - at).abs() < length / count * .5,
          );
          samples[at] = _label(destination);
        }
      }
      final schedule = tracks[i]['schedule'] as List?;
      final pauses = <double, int>{};
      if (schedule != null) {
        for (final stop in schedule) {
          final at = (stop['meters'] as num).toDouble();
          samples.removeWhere(
            (m, label) => label == null && (m - at).abs() < length / count * .5,
          );
          samples[at] = stop['name'];
          pauses[at] = stop['pause'];
        }
      }
      var k = 1;
      for (final m in samples.keys.toList()..sort()) {
        while (k + 1 < line.length && line[k][2] < m) {
          k++;
        }
        final a = line[k - 1], b = line[k];
        final f = (m - a[2]) / (b[2] - a[2]);
        final seconds = roadbook
            ? elapsed +
                  (schedule == null
                      ? durations[i] * m / length
                      : scheduleTime(schedule, m))
            : times == null
            ? (distance + m) * duration / total
            : (elapsed +
                      (times[k - 1] -
                              times.first +
                              (times[k] - times[k - 1]) * f) /
                          1000) *
                  duration /
                  recorded;
        final stop = <String, dynamic>{
          'point': [for (var j = 0; j < 2; j++) a[j] + (b[j] - a[j]) * f],
          'stage': i,
          'at': m,
          'meters': distance + m,
          'seconds': seconds.round(),
          if (pauses[m] != null) 'pause': pauses[m],
          'name': samples[m],
        };
        stops.add(stop);
      }
      lines.add(line);
      distance += length;
      if (roadbook) elapsed += durations[i];
      if (times != null) elapsed += (times.last - times.first) / 1000;
    }
    return {
      'start': start.millisecondsSinceEpoch ~/ 1000,
      'title': title,
      if (navigation) 'tracks': tracks,
      'duration': duration,
      'distance': total,
      'timing': roadbook
          ? 'Roadbook · pauses comprises'
          : usePlanned
          ? 'Horaires de la sortie'
          : timed
          ? 'Durée du GPX'
          : cycling
          ? 'Estimation selon la pratique'
          : 'Estimation à 50 km/h',
      'timed': timed,
      'lines': lines,
      'stops': stops,
    };
  }
}
