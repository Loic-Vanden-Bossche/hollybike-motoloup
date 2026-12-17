import 'dart:convert';
import 'dart:math' as math;

/// The WebView only needs the route and a small set of equally spaced profiles.
/// Parse and resample off the UI isolate. Distances are in metres.
String prepareReplay(String raw) {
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
  final coords = geometry['coordinates'] as List;
  final properties = feature['properties'] as Map? ?? const {};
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
  final route = points.length <= limit
      ? points
      : List.generate(
          limit,
          (i) => points[(i * (points.length - 1) / (limit - 1)).round()],
        );
  return jsonEncode({'points': route, 'metrics': metrics});
}
