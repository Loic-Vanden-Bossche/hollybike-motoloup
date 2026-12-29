import 'dart:convert';

import '../navigation/cycle_guidance.dart';

import 'dart:math' as math;

(List, Map) _readLine(String raw) {
  final root = jsonDecode(raw) as Map<String, dynamic>;
  final feature = root['type'] == 'FeatureCollection'
      ? (root['features'] as List).whereType<Map>().firstWhere(
          (f) => f['geometry']?['type'] == 'LineString',
          orElse: () => throw const FormatException('Tracé absent'),
        )
      : root;
  final geometry = feature['geometry'] ?? feature;
  if (geometry['type'] != 'LineString') {
    throw const FormatException('Tracé non pris en charge');
  }
  return (
    geometry['coordinates'] as List,
    feature['properties'] as Map? ?? const {},
  );
}

List<int>? _times(Map properties, int count) {
  final values = properties['coordTimes'];
  if (values is! List || values.length != count || count < 2) return null;
  final times = <int>[];
  for (final value in values) {
    if (value is! String) return null;
    final stamp = DateTime.tryParse(value)?.millisecondsSinceEpoch;
    if (stamp == null || (times.isNotEmpty && stamp < times.last)) return null;
    times.add(stamp);
  }
  return times.last == times.first ? null : times;
}

/// Retain stops and timestamps, without sending the other riders' metrics.
/// Skip invalid traces instead of extrapolating a rider's position.
List<List<num>> prepareCompanion(String raw) {
  final (coords, properties) = _readLine(raw);
  final times = _times(properties, coords.length);
  if (times == null) return [];
  final count = math.min(1024, times.length);
  return List.generate(count, (i) {
    final index = (i * (times.length - 1) / (count - 1)).round();
    final p = coords[index] as List;
    final x = p[0] as num;
    final y = p[1] as num;
    if (!x.isFinite || !y.isFinite || x.abs() > 180 || y.abs() > 85) {
      throw const FormatException('Position invalide');
    }
    return [x, y, times[index]];
  });
}

/// The WebView only needs the route and a small set of equally spaced profiles.
/// Parse and resample off the UI isolate. Distances are in metres.
String prepareReplay(String raw) {
  final (coords, properties) = _readLine(raw);
  final points = <List<double>>[];
  final indices = <int>[];
  var distance = 0.0;
  for (var i = 0; i < coords.length; i++) {
    final point = coords[i] as List;
    final lon = (point[0] as num).toDouble();
    final lat = (point[1] as num).toDouble();
    if (!lon.isFinite || !lat.isFinite || lon.abs() > 180 || lat.abs() > 85) {
      throw const FormatException('Position invalide');
    }
    if (points.isNotEmpty) {
      final last = points.last;
      const rad = math.pi / 180;
      final x = math.sin((lon - last[0]) * rad / 2);
      final y = math.sin((lat - last[1]) * rad / 2);
      final h = y * y + x * x * math.cos(lat * rad) * math.cos(last[1] * rad);
      final step = 12742000 * math.asin(math.sqrt(h.clamp(0, 1)));
      if (step < .001) {
        indices.last = i;
        continue;
      }
      distance += step;
    }
    points.add([lon, lat, distance]);
    indices.add(i);
  }
  if (points.length < 2) throw const FormatException('Tracé incomplet');

  const intervals = 240;
  final metrics = <Map<String, Object>>[];
  void add(String label, String unit, int palette, List<double> samples) {
    metrics.add({
      'label': label,
      'unit': unit,
      'palette': palette,
      'values': samples,
    });
  }

  // Point series have N entries, segment series N-1 (ending at the next point).
  // Do not fill missing GPS measurements with zero.
  List<double>? aligned(dynamic list) {
    if (list is! List ||
        (list.length != coords.length && list.length != coords.length - 1)) {
      return null;
    }
    final offset = coords.length - list.length;
    final values = <double>[];
    for (final index in indices) {
      final v = list[math.max(0, index - offset)];
      if (v is! num || !v.isFinite) return null;
      values.add(v.toDouble());
    }
    return values;
  }

  double sample(List<double> values, double d) {
    var lo = 0, hi = points.length - 1;
    while (lo + 1 < hi) {
      final mid = (lo + hi) ~/ 2;
      if (points[mid][2] < d) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final t = (d - points[lo][2]) / (points[hi][2] - points[lo][2]);
    return values[lo] + t * (values[hi] - values[lo]);
  }

  List<double> profile(List<double> values, [double scale = 1]) =>
      List.generate(
        intervals + 1,
        (i) => sample(values, distance * i / intervals) * scale,
      );

  final altitude =
      aligned(properties['rawAltitude']) ??
      aligned(properties['elevations']) ??
      aligned([for (final p in coords) p.length > 2 ? p[2] : null]);
  if (altitude != null) add('Altitude', 'm', 0, profile(altitude));
  final speed =
      aligned(properties['speed']) ?? aligned(properties['gpsSpeedMps']);
  if (speed != null) add('Vitesse', 'km/h', 1, profile(speed, 3.6));
  if (altitude != null && distance >= 20) {
    final radius = math.min(250.0, distance / 8);
    add(
      'Pente',
      '%',
      2,
      List.generate(intervals + 1, (i) {
        final d = distance * i / intervals;
        final a = math.max(0.0, d - radius), b = math.min(distance, d + radius);
        return 100 * (sample(altitude, b) - sample(altitude, a)) / (b - a);
      }),
    );
  }
  const extras = {
    'accuracyM': ('Précision', 'm'),
    'gpsSpeedMps': ('Vitesse GPS', 'km/h'),
    'speedDeltaGpsMinusEkfMps': ('Écart GPS–EKF', 'km/h'),
    'ekfVxMps': ('EKF Vx', 'km/h'),
    'ekfVyMps': ('EKF Vy', 'km/h'),
    'ekfSpeedMps': ('Vitesse EKF', 'km/h'),
    'headingDeg': ('Cap', '°'),
    'dtSeconds': ('Intervalle', 's'),
    'segmentDistanceM': ('Distance du segment', 'm'),
    'cumulativeDistanceM': ('Distance cumulée', 'm'),
    'elevationDeltaM': ('Variation d’altitude', 'm'),
    'cumulativeElevationGainM': ('Dénivelé positif', 'm'),
    'cumulativeElevationLossM': ('Dénivelé négatif', 'm'),
    'linearAccelerationMps2': ('Accélération', 'm/s²'),
    'gForce': ('Force G', 'G'),
    'jerkMps3': ('Jerk', 'm/s³'),
    'rawLatitude': ('Latitude brute', '°'),
    'rawLongitude': ('Longitude brute', '°'),
    'smoothedLatitude': ('Latitude lissée', '°'),
    'smoothedLongitude': ('Longitude lissée', '°'),
  };
  for (final entry in extras.entries) {
    final values = aligned(properties[entry.key]);
    if (values == null) continue;
    final (label, unit) = entry.value;
    add(label, unit, 2, profile(values, unit == 'km/h' ? 3.6 : 1));
  }
  // Bound projection cost on long recordings. Keep endpoints and true distances.
  const limit = 16000;
  final count = math.min(limit, points.length);
  int index(int i) => (i * (points.length - 1) / (count - 1)).round();
  final times = _times(properties, coords.length);
  final schedule = _schedule(properties['roadbook'], indices, points);
  return jsonEncode({
    if (properties['activity'] is String) 'activity': properties['activity'],
    if (properties['kph'] is num) 'kph': properties['kph'],
    'schedule': ?schedule,
    'navigation': ?_navigation(properties, indices, points),
    'points': List.generate(count, (i) => points[index(i)]),
    'metrics': metrics,
    if (times != null)
      'times': List.generate(count, (i) => times[indices[index(i)]]),
  });
}

// Exact vertex distances survive replay resampling and duplicated coordinates.
// Old GPX files without road references can still use geometric bend cues.
Map<String, dynamic>? _navigation(
  Map properties,
  List<int> indices,
  List<List<double>> points,
) {
  final book = properties['roadbook'];
  final meta = book is Map ? book : properties;
  final rules = meta['doc'] is Map ? meta['doc'] as Map : meta;
  final entries = meta['junctions'];
  final marks = <Map<String, dynamic>>[];
  if (entries is List && entries.length <= 90000) {
    var cursor = 1;
    for (final item in entries.whereType<Map>()) {
      final i = item['index'];
      if (i is! int || i <= 0 || i >= indices.last || item['road'] is! String) {
        continue;
      }
      while (cursor < indices.length - 1 && indices[cursor] < i) {
        cursor++;
      }
      if (indices[cursor] != i) continue;
      final road = (item['road'] as String)
          .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
          .trim();
      marks.add({
        'at': points[cursor][2],
        'road': road.length <= 80 ? road : '',
        'circle': item['roundabout'] == true,
      });
      cursor++;
      if (cursor >= indices.length - 1) break;
    }
  }
  if (marks.isEmpty &&
      rules['avoidHighways'] != true &&
      rules['avoidTolls'] != true) {
    return null;
  }
  return {
    'marks': marks,
    'avoidHighways': rules['avoidHighways'] == true,
    'avoidTolls': rules['avoidTolls'] == true,
  };
}

/// Seconds relative to departure. The event, not the editor's draft start,
/// anchors every stage. Ignore malformed metadata without losing a valid GPX.
List<Map<String, dynamic>>? _schedule(
  dynamic book,
  List<int> indices,
  List<List<double>> points,
) {
  if (book is! Map || book['version'] != 1 || book['doc'] is! Map) return null;
  final stops = book['doc']['stops'], legs = book['sections'];
  if (stops is! List ||
      stops.length < 2 ||
      stops.length > 24 ||
      legs is! List ||
      legs.length != stops.length - 1) {
    return null;
  }
  final result = <Map<String, dynamic>>[];
  var seconds = 0.0, index = 0;
  for (var i = 0; i < stops.length; i++) {
    final s = stops[i];
    if (s is! Map ||
        s['name'] is! String ||
        s['name'].length > 80 ||
        s['pause'] is! int ||
        s['pause'] < 0 ||
        s['pause'] > 360 ||
        !const {'pause', 'view', 'food', 'fuel', 'via'}.contains(s['kind'])) {
      return null;
    }
    if (i > 0) {
      final leg = legs[i - 1];
      if (leg is! Map ||
          leg['end'] is! int ||
          leg['end'] <= indices[index] ||
          leg['seconds'] is! num ||
          leg['seconds'] <= 0 ||
          leg['seconds'] > 86400) {
        return null;
      }
      while (index < indices.length && indices[index] < leg['end']) {
        index++;
      }
      if (index == indices.length || indices[index] != leg['end']) return null;
      seconds += leg['seconds'];
    }
    final pause = s['pause'] as int;
    result.add({
      'name': s['name'],
      'kind': s['kind'],
      'meters': points[index][2],
      'pause': pause,
      'arrival': seconds.round(),
      'departure': seconds.round() + pause * 60,
    });
    seconds += pause * 60;
  }
  return index == points.length - 1 ? result : null;
}

int stageSeconds(Map track) {
  final schedule = track['schedule'] as List?;
  if (schedule != null) return schedule.last['departure'];
  final meters = track['points'].last[2] as num;
  final times = track['times'] as List?;
  if (times != null) {
    final seconds = (times.last - times.first) / 1000;
    final speed = meters * 3.6 / seconds;
    if (speed >= 4 && speed <= 140) return seconds.round();
  }
  return math.max(
    60,
    (meters * 3.6 / cycleSpeed(track['activity'] ?? 'moto', track['kph']))
        .round(),
  );
}

double scheduleTime(List schedule, double meters) {
  for (var i = 1; i < schedule.length; i++) {
    final a = schedule[i - 1], b = schedule[i];
    if (meters == a['meters']) return a['arrival'].toDouble();
    if (meters <= b['meters']) {
      final f = (meters - a['meters']) / (b['meters'] - a['meters']);
      return a['departure'] + f * (b['arrival'] - a['departure']);
    }
  }
  return schedule.last['arrival'].toDouble();
}

/// Keep the public shape immutable when the organizer edits this event's stops.
List? stageSchedule(List? source, List<int>? pauses) {
  if (source == null ||
      pauses == null ||
      pauses.length != source.length ||
      pauses.any((m) => m < 0 || m > 360)) {
    return source;
  }
  var shift = 0;
  return [
    for (final (i, stop) in source.indexed)
      (() {
        final arrival = (stop['arrival'] as int) + shift;
        shift += (pauses[i] - (stop['pause'] as int)) * 60;
        return {
          ...stop as Map<String, dynamic>,
          'arrival': arrival,
          'pause': pauses[i],
          'departure': arrival + pauses[i] * 60,
        };
      })(),
  ];
}
