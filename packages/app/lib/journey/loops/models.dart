import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/cycling/cycle_surface.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:intl/intl.dart';

typedef Json = Map<String, dynamic>;

String durationLabel(int minutes) {
  final hours = minutes ~/ 60, left = minutes % 60;
  if (hours == 0) return '$left min';
  return left == 0 ? '$hours h' : '$hours h ${left.toString().padLeft(2, '0')}';
}

String timeLabel(int stamp, {int? reference}) {
  final date = DateTime.fromMillisecondsSinceEpoch(stamp);
  final today = DateTime.fromMillisecondsSinceEpoch(
    reference ?? DateTime.now().millisecondsSinceEpoch,
  );
  final same =
      today.year == date.year &&
      today.month == date.month &&
      today.day == date.day;
  return DateFormat(same ? 'HH:mm' : 'dd/MM · HH:mm', 'fr_FR').format(date);
}

String marginLabel(int? spare, int margin) => spare == null
    ? 'Sans heure limite'
    : spare < margin
    ? '${margin - spare} min de marge manquantes'
    : '$spare min de marge';

String loopIssue(Object e) {
  if (e is FormatException) return e.message;
  if (e is DioException) {
    return switch (e.response?.statusCode) {
      400 => 'Vérifiez les coordonnées, le profil et les horaires.',
      409 => 'La collection a changé. Actualisez la liste avant de continuer.',
      429 => 'Calculs en cours. Patientez un instant.',
      503 => 'Calcul indisponible sur ce serveur. Essayez un autre itinéraire.',
      _ => 'Serveur indisponible. Vérifiez la connexion et réessayez.',
    };
  }
  return 'Données indisponibles. Vérifiez la connexion et réessayez.';
}

const placeKinds = {
  'pass': 'Col',
  'greenway': 'Voie verte',
  'view': 'Point de vue',
  'village': 'Village',
  'other': 'Autre lieu',
};

class LoopPlace {
  final String name, kind;
  final Point point;
  const LoopPlace(this.name, this.point, [this.kind = 'other']);
  String get label =>
      '${point[1].toStringAsFixed(5)}, ${point[0].toStringAsFixed(5)}';
  Json json() => {'name': name, 'point': point, 'kind': kind};
  factory LoopPlace.read(Map data) =>
      LoopPlace(data['name'], coordinates(data['point'])!, data['kind']);
}

class LoopDraft {
  final DateTime departure, deadline;
  final int pause, margin;
  final int? maxAscent, trailPercent;
  final CycleProfile? cycle;
  final String profile;
  final bool avoidHighways, avoidTolls, tailwind;
  final double? budget, liters, price;
  final LoopPlace start;
  final LoopPlace? end;
  final List<LoopPlace> via;
  const LoopDraft({
    required this.start,
    this.end,
    this.via = const [],
    required this.departure,
    required this.deadline,
    this.pause = 30,
    this.margin = 15,
    this.cycle,
    this.maxAscent,
    this.trailPercent,
    this.tailwind = false,
    this.profile = 'winding',
    this.avoidHighways = true,
    this.avoidTolls = true,
    this.budget,
    this.liters,
    this.price,
  });
  int get available =>
      deadline.difference(departure).inMinutes - pause - margin;
  String get activity => cycle?.activity ?? 'moto';
  String? get error {
    if (!deadline.isAfter(departure)) {
      return 'L’heure limite doit suivre le départ. Sélectionnez le lendemain si nécessaire.';
    }
    if (deadline.difference(departure) > const Duration(days: 2)) {
      return 'Le retour doit être prévu dans les 48 heures.';
    }
    if (pause < 0 || pause > 720 || margin < 0 || margin > 720) {
      return 'Les pauses et la marge doivent rester entre 0 et 720 min.';
    }
    if (available <= 0) {
      return 'Les pauses et la marge ne laissent aucun temps de route.';
    }
    if (via.length > 10) return 'Sélectionnez 10 lieux au maximum.';
    if (cycle == null &&
        budget != null &&
        (budget! <= 0 || (liters ?? 0) <= 0 || (price ?? 0) <= 0)) {
      return 'Indiquez le budget, la consommation et le prix au litre.';
    }
    return null;
  }

  Json body() {
    if (error != null) throw FormatException(error!);
    return {
      'start': start.point,
      'end': ?end?.point,
      'activity': activity,
      'departure': departure.millisecondsSinceEpoch,
      'deadline': deadline.millisecondsSinceEpoch,
      'pause': pause,
      'margin': margin,
      if (via.isNotEmpty) 'via': [for (final place in via) place.point],
      if (cycle != null) ...{
        'kph': cycle!.kph,
        'technical': cycle!.technical,
        'tailwind': tailwind,
        'maxAscent': ?maxAscent,
        'trailPercent': ?trailPercent,
      } else ...{
        'profile': profile,
        'avoidHighways': avoidHighways,
        'avoidTolls': avoidTolls,
        if (budget != null) ...{
          'budget': budget,
          'price': price,
          'liters': liters,
        },
      },
    };
  }
}

class LoopChoice {
  final String name;
  final SoloPlan plan;
  final Json result;
  final int margin, departure;
  int get arrival => result['arrival'];
  int? get spare => result['spare'];
  bool get compatible =>
      result['compatible'] == true && (spare == null || spare! >= margin);
  LoopChoice._(this.name, this.plan, this.result, this.margin, this.departure);

  factory LoopChoice.read(Json data, LoopDraft draft) {
    final path = <Point>[];
    final junctions = <Json>[], terrain = <Json>[], sections = <Json>[];
    final altitudes = <double?>[];
    double lanes = 0;
    var lanesKnown = true;
    for (final leg in data['legs'] as List) {
      final shape = (leg['shape'] as List).map(coordinates).toList();
      final extra = leg['cycle'];
      if (shape.length < 2 ||
          path.length + shape.length > 90002 ||
          shape.contains(null) ||
          draft.cycle != null && extra is! Map ||
          path.isNotEmpty && metersBetween(path.last, shape.first!) > 5) {
        throw const FormatException(
          'Les portions du parcours ne se rejoignent pas.',
        );
      }
      final offset = math.max(0, path.length - 1);
      for (final mark
          in (leg['junctions'] as List? ?? const []).whereType<Map>()) {
        final i = mark['index'];
        if (i is int && i > 0 && i < shape.length - 1) {
          junctions.add({...mark, 'index': offset + i});
        }
      }
      if (extra is Map) {
        final h = extra['elevations'], ratio = extra['cyclePercent'];
        if (ratio is num) {
          lanes += ratio * (leg['meters'] as num);
        } else {
          lanesKnown = false;
        }
        for (final part
            in (extra['terrain'] as List? ?? const []).whereType<Map>()) {
          final a = part['from'], b = part['to'];
          if (a is int && b is int && a >= 0 && b > a && b < shape.length) {
            terrain.add({...part, 'from': a + offset, 'to': b + offset});
          }
        }
        for (var i = path.isEmpty ? 0 : 1; i < shape.length; i++) {
          final z = h is List && h.length == shape.length ? h[i] : null;
          altitudes.add(z is num && z.isFinite ? z.toDouble() : null);
        }
      }
      path.addAll(shape.skip(path.isEmpty ? 0 : 1).nonNulls);
      sections.add({'end': path.length - 1, 'seconds': leg['seconds']});
    }
    if (path.length < 2 ||
        metersBetween(path.first, draft.start.point) > 151 ||
        metersBetween(path.last, (draft.end ?? draft.start).point) > 151 ||
        data['seconds'] is! int ||
        data['seconds'] <= 0 ||
        data['meters'] is! int ||
        data['meters'] <= 0) {
      throw const FormatException(
        'La proposition ne relie pas le départ à l’arrivée.',
      );
    }
    final visits = [...draft.via];
    // The router omits a first or last visit coinciding with an endpoint.
    // Keep its name in the list, but never invent a zero-duration leg.
    if (visits.isNotEmpty &&
        metersBetween(visits.first.point, draft.start.point) < 20) {
      visits.removeAt(0);
    }
    if (visits.isNotEmpty &&
        visits.length == sections.length &&
        metersBetween(visits.last.point, path.last) <= 151) {
      visits.removeLast();
    }
    if (draft.via.isNotEmpty && visits.length + 1 != sections.length) {
      throw const FormatException(
        'Le nombre de liaisons ne correspond pas aux lieux choisis.',
      );
    }
    final name = data['name'] as String;
    final destination = draft.end?.name ?? draft.start.name;
    final plan = SoloPlan(
      SoloMode.loop,
      'Boucle $name · $destination',
      path,
      data['meters'],
      data['seconds'],
      cycle: draft.cycle,
      heights: altitudes,
      junctions: junctions,
      via: draft.via.isEmpty
          ? destination
          : draft.via.map((v) => v.name).join(' · '),
      options: SoloRouteOptions(
        winding: draft.profile == 'winding',
        avoidHighways: draft.avoidHighways,
        avoidTolls: draft.avoidTolls,
      ),
      analysis: {
        'deadline': draft.deadline.millisecondsSinceEpoch,
        // Keep only requested stops. The router's intermediate waypoints
        // shape the loop but do not count as visits in personal guidance.
        'roadbook': {
          'version': 1,
          'doc': {
            'stops': [
              {'name': 'Départ', 'kind': 'via', 'pause': 0},
              for (final stop in visits)
                {'name': stop.name, 'kind': 'view', 'pause': 0},
              {'name': 'Arrivée', 'kind': 'via', 'pause': 0},
            ],
            'avoidHighways': draft.avoidHighways,
            'avoidTolls': draft.avoidTolls,
          },
          'junctions': junctions,
          'sections': draft.via.isEmpty
              ? [
                  {'end': path.length - 1, 'seconds': data['seconds']},
                ]
              : sections,
        },
        'margin': draft.margin,
        'pause': draft.pause,
        'departure': draft.departure.millisecondsSinceEpoch,
        if (draft.cycle != null) ...{
          'variant': data['legs'].first['cycle']['variant'] ?? 'direct',
          'terrain': terrain,
          'ascent': ?data['ascent'],
          'knownPercent': data['knownPercent'] ?? 0,
          ...surfaceCoverage(path, terrain),
          if (lanesKnown) 'cyclePercent': (lanes / data['meters']).round(),
          'checked': DateTime.now().millisecondsSinceEpoch,
        },
      },
    );
    return LoopChoice._(
      name,
      plan,
      data,
      draft.margin,
      draft.departure.millisecondsSinceEpoch,
    );
  }
}

/// Compare short samples against the recorded lines, never against a straight
/// bridge across a GPS gap. The grid and candidate outlines stay on the phone.
typedef Discovery = ({int? unknown, int? percent, List<List<Point>> lines});
typedef DiscoveryQuery = ({
  List<List<Point>> plans,
  List<RoadLine> traces,
  bool complete,
});

List<Discovery> compareRecorded(DiscoveryQuery query) {
  final plans = query.plans;
  Discovery empty() => (unknown: null, percent: null, lines: <List<Point>>[]);
  if (plans.isEmpty || query.traces.isEmpty) {
    return [for (final _ in plans) empty()];
  }
  final origin = plans.first.first;
  final dx = 111195 * math.cos(origin[1] * math.pi / 180), dy = 111195.0;
  (double, double) xy(double x, double y) =>
      (((x - origin[0] + 540) % 360 - 180) * dx, (y - origin[1]) * dy);
  final cells = <(int, int), List<(double, double)>>{};
  double minX = 0, maxX = 0, minY = 0, maxY = 0;
  for (final p in plans.expand((v) => v)) {
    final (x, y) = xy(p[0], p[1]);
    minX = math.min(minX, x);
    maxX = math.max(maxX, x);
    minY = math.min(minY, y);
    maxY = math.max(maxY, y);
  }
  final overlays = <List<Point>>[];
  var covered = true, samples = 0;
  outer:
  for (final trace in query.traces) {
    final near = <Point>[];
    for (var i = 1; i < trace.length; i++) {
      final a = trace[i - 1], b = trace[i];
      final (x, y) = xy(a.$1, a.$2);
      final (xx, yy) = xy(b.$1, b.$2);
      if (math.max(x, xx) < minX - 1000 ||
          math.min(x, xx) > maxX + 1000 ||
          math.max(y, yy) < minY - 1000 ||
          math.min(y, yy) > maxY + 1000) {
        if (near.length >= 2) overlays.add([...near]);
        near.clear();
        continue;
      }
      final count = (math.sqrt(math.pow(xx - x, 2) + math.pow(yy - y, 2)) / 28)
          .ceil();
      if (count > 180) {
        covered = false;
        if (near.length >= 2) overlays.add([...near]);
        near.clear();
        continue;
      }
      if (near.isEmpty) near.add([a.$1, a.$2]);
      near.add([b.$1, b.$2]);
      for (var j = 0; j <= count; j++) {
        if (++samples > 300000) {
          covered = false;
          break outer;
        }
        final t = count == 0 ? 0 : j / count;
        final px = x + (xx - x) * t, py = y + (yy - y) * t;
        cells.putIfAbsent(((px / 40).floor(), (py / 40).floor()), () => []).add(
          (px, py),
        );
      }
    }
    if (near.length >= 2) overlays.add(near);
  }
  bool known(double x, double y) {
    final cx = (x / 40).floor(), cy = (y / 40).floor();
    for (var i = cx - 1; i <= cx + 1; i++) {
      for (var j = cy - 1; j <= cy + 1; j++) {
        for (final p in cells[(i, j)] ?? const <(double, double)>[]) {
          if ((p.$1 - x) * (p.$1 - x) + (p.$2 - y) * (p.$2 - y) <= 40 * 40) {
            return true;
          }
        }
      }
    }
    return false;
  }

  Discovery compare(List<Point> path) {
    var sum = 0.0, unknown = 0.0;
    for (var i = 1; i < path.length; i++) {
      final a = path[i - 1], b = path[i];
      final (x, y) = xy(a[0], a[1]);
      final (xx, yy) = xy(b[0], b[1]);
      final d = math.sqrt(math.pow(xx - x, 2) + math.pow(yy - y, 2));
      if (d > 5000) return empty();
      final n = (d / 35).ceil();
      sum += d;
      for (var j = 0; j < n; j++) {
        final t = (j + .5) / n;
        if (!known(x + (xx - x) * t, y + (yy - y) * t)) unknown += d / n;
      }
    }
    return (
      unknown: unknown.round(),
      percent: sum > 0 && covered && query.complete
          ? (unknown * 100 / sum).round()
          : null,
      lines: overlays,
    );
  }

  return plans.map(compare).toList();
}
