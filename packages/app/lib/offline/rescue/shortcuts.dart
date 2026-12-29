import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../journey/navigation/guide_conditions.dart';
import '../../journey/navigation/guide_route.dart';
import '../../journey/navigation/guide_session.dart';
import '../pack.dart';
import 'network.dart';
import 'road_graph.dart';

class LocalChoice {
  final String name;
  final GuideRoute? route;
  final double target;
  final int seconds, extraSeconds;
  final DateTime checked;
  final bool verified;
  final List<String> skipped;
  final String? problem;
  final List<Location> known;
  const LocalChoice({
    required this.name,
    required this.route,
    required this.target,
    required this.checked,
    this.seconds = 0,
    this.extraSeconds = 0,
    this.skipped = const [],
    this.verified = true,
    this.problem,
    this.known = const [],
  });
}

typedef _Request = ({
  GuideRoute plan,
  Location here,
  double at,
  Set<String> blocked,
});
_Request _request(GuideSession session) => (
  plan: session.original,
  here: session.fix!.point,
  at: session.plannedAt,
  blocked: {...session.blocked},
);
List<String> _skipped(_Request trip, double target) => [
  for (final stop in trip.plan.checkpoints)
    if (stop.at > trip.at + 10 &&
        stop.at < target - 10 &&
        (stop.kind != 'via' || stop.pause > 0))
      stop.label,
];

LocalChoice _choice(
  _Request trip,
  String name,
  RoadPath? path,
  double target,
  DateTime checked, {
  bool verified = true,
  bool retreat = false,
  String? problem,
  List<Location> known = const [],
}) => LocalChoice(
  name: name,
  route: path?.guide(trip.plan, merge: !retreat),
  target: target,
  checked: checked,
  seconds: path?.seconds ?? 0,
  verified: verified,
  problem: problem,
  known: known,
  extraSeconds: path == null
      ? 0
      : path.seconds - guideSeconds(trip.plan, trip.at, target),
  skipped: retreat ? const [] : _skipped(trip, target),
);

Future<List<LocalChoice>> localReturns(Pack pack, GuideSession session) async {
  if (!session.localReady(DateTime.now().millisecondsSinceEpoch) ||
      !session.deviated) {
    return [];
  }
  return compute(_returns, (pack.dir.path, _request(session)));
}

Future<List<LocalChoice>> _returns((String, _Request) args) async {
  final (dir, trip) = args;
  final network = await readNetwork(dir);
  if (network == null) return [];
  final plan = trip.plan;
  final stop = plan.checkpoints
      .where((s) => s.at > trip.at + 12 && (s.pause > 0 || s.kind != 'via'))
      .firstOrNull;
  final near = math.min(trip.at + 300, stop?.at ?? plan.length);
  final meeting = plan.checkpoints
      .where(
        (s) =>
            s.at > near + 30 &&
            const {'meeting', 'regroup', 'group'}.contains(s.kind),
      )
      .firstOrNull;
  LocalChoice towards(String label, double d) => _choice(
    trip,
    label,
    network.roads.route(trip.here, plan.point(d), plan, trip.blocked),
    d,
    network.saved,
  );
  return [
    towards('Retour au tracé', near),
    if ((meeting?.at ?? plan.length) > near + 30)
      towards(
        meeting?.label ?? 'Rejoindre l’arrivée',
        meeting?.at ?? plan.length,
      ),
  ];
}

typedef _Place = ({String name, Location point, DateTime? checked});
Future<List<LocalChoice>> localStops(
  Pack pack,
  GuideSession session,
  String fuel, {
  String category = 'fuel',
}) async {
  if (!session.localReady(DateTime.now().millisecondsSinceEpoch) ||
      session.off ||
      session.connector != null ||
      session.original.cycling && category == 'fuel') {
    return [];
  }
  final trip = _request(session);
  final places = <_Place>[];
  for (final data in (category == 'fuel' ? pack.stations : pack.rescuePlaces)) {
    try {
      final point = Location.read(data['point']);
      if (point.distance(trip.here) > 20000) continue;
      final String name;
      final int? time;
      if (category == 'fuel') {
        if (trip.plan.avoidHighways && data['highway'] == true) continue;
        final rate = data['fuels']?[fuel];
        if (rate is! Map ||
            rate['price'] is! num ||
            rate['price'] <= 0 ||
            rate['updated'] is! int) {
          continue;
        }
        time = rate['updated'];
        name = [
          data['brand'] ?? data['adresse'],
          data['ville'],
          fuel,
        ].whereType<String>().join(' · ');
      } else {
        if (data['category'] != category) continue;
        time = data['verified'] as int?;
        name = data['name'] as String;
      }
      places.add((
        name: name,
        point: point,
        checked: time == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(time),
      ));
    } on FormatException {
      continue;
    } on TypeError {
      continue;
    }
  }
  places.sort(
    (a, b) =>
        a.point.distance(trip.here).compareTo(b.point.distance(trip.here)),
  );
  return compute(_stops, (
    pack.dir.path,
    trip,
    places.take(12).toList(),
    pack.saved,
  ));
}

Future<List<LocalChoice>> _stops(
  (String, _Request, List<_Place>, DateTime) args,
) async {
  final (dir, trip, places, saved) = args;
  final network = await readNetwork(dir);
  if (network == null) return [];
  final plan = trip.plan;
  final next =
      plan.checkpoints.where((s) => s.at > trip.at + 10).firstOrNull?.at ??
      plan.length;
  final target = math.min(trip.at + 500, next);
  final result = <LocalChoice>[];
  for (final place in places) {
    final outgoing = network.roads.route(
      trip.here,
      place.point,
      plan,
      trip.blocked,
    );
    final back = outgoing == null
        ? null
        : network.roads.route(
            place.point,
            plan.point(target),
            plan,
            trip.blocked,
          );
    result.add(
      _choice(
        trip,
        place.name,
        back == null ? null : outgoing!.then(back),
        target,
        place.checked ?? saved,
        verified: place.checked != null,
      ),
    );
    if (result.where((s) => s.route != null).length >= 4) break;
  }
  result.sort(
    (a, b) => (a.route == null ? 1 << 30 : a.seconds).compareTo(
      b.route == null ? 1 << 30 : b.seconds,
    ),
  );
  return result;
}

Future<List<RoadSection>> localSections(Pack pack, GuideSession session) async {
  if (!session.localReady(DateTime.now().millisecondsSinceEpoch)) return [];
  return compute(_sections, (pack.dir.path, _request(session)));
}

Future<List<RoadSection>> _sections((String, _Request) args) async {
  final network = await readNetwork(args.$1);
  return network?.roads.sections(args.$2.plan, args.$2.at) ?? [];
}

Future<LocalChoice?> localBypass(
  Pack pack,
  GuideSession session,
  RoadSection section,
) async {
  if (!session.localReady(DateTime.now().millisecondsSinceEpoch)) return null;
  return compute(_bypass, (pack.dir.path, _request(session), section));
}

Future<LocalChoice?> _bypass((String, _Request, RoadSection) args) async {
  final (dir, trip, part) = args;
  final network = await readNetwork(dir);
  if (network == null) return null;
  final target = math.min(trip.plan.length, part.end + 25);
  final path = network.roads.route(
    trip.here,
    trip.plan.point(target),
    trip.plan,
    {...trip.blocked, ...part.keys},
  );
  return _choice(trip, 'Détour local', path, target, network.saved);
}

Future<LocalChoice?> localRetreat(
  Pack pack,
  GuideSession session,
  List<List<int>> fixes,
  List<int> breaks,
) async {
  if (!session.original.cycling ||
      !session.localReady(DateTime.now().millisecondsSinceEpoch)) {
    return null;
  }
  final start = math.max(0, fixes.length - 2500);
  return compute(_retreat, (
    pack.dir.path,
    _request(session),
    fixes.sublist(start),
    breaks.map((i) => i - start).where((i) => i > 0).toSet(),
  ));
}

Future<LocalChoice?> _retreat(
  (String, _Request, List<List<int>>, Set<int>) args,
) async {
  final (dir, trip, fixes, gaps) = args;
  final network = await readNetwork(dir);
  if (network == null) return null;
  return inspectReturn(
    network,
    trip.plan,
    trip.here,
    trip.blocked,
    fixes,
    gaps,
  );
}

/// Never shortcut a gap in the recorded path. A reverse trip needs a
/// documented directed road in the same corridor, including at a bridge.
LocalChoice inspectReturn(
  RescueNetwork network,
  GuideRoute plan,
  Location here,
  Set<String> blocked,
  List<List<int>> fixes,
  Set<int> gaps,
) {
  final known = <Location>[here];
  final trip = (plan: plan, here: here, at: 0.0, blocked: blocked);
  LocalChoice report(String? issue, [RoadPath? path]) => _choice(
    trip,
    'Dernier embranchement',
    path,
    0,
    network.saved,
    retreat: true,
    problem: issue,
    known: known,
  );
  if (fixes.length < 2) return report('Aucun historique GPS exploitable.');
  final candidates = network.intersections
      .where((p) => here.distance(p) < 8000)
      .toList();
  double walked = 0;
  final measures = <List<double>>[
    [...here.coordinates, 0],
  ];
  for (var i = fixes.length - 1; i >= 0; i--) {
    final f = fixes[i];
    final p = Location(f[1] / 1e5, f[2] / 1e5);
    final distance = known.last.distance(p);
    if (gaps.contains(i + 1) ||
        f[4] <= 0 ||
        f[4] > 250 ||
        distance > (i == fixes.length - 1 ? 25 : 80) ||
        i < fixes.length - 1 && fixes[i + 1][0] - f[0] > 30000) {
      return report(
        'Rupture GPS ou précision insuffisante. Retour continu impossible.',
      );
    }
    if (distance < 1) continue;
    walked += distance;
    known.add(p);
    measures.add([...p.coordinates, walked]);
    if (walked < 35) continue;
    if (walked > 8000) break;
    final junction = candidates
        .where((point) => point.distance(p) <= 12)
        .firstOrNull;
    if (junction == null) continue;
    final road = network.roads.route(here, junction, plan, blocked);
    if (road == null ||
        (road.meters - walked).abs() > math.max(25, walked * .12)) {
      return report(
        'Sens interdit, passage à pied ou liaison non vérifiée. Suivez uniquement les portions reconnues.',
      );
    }
    final record = GuideRoute.read({
      'points': measures,
      'activity': plan.activity,
    });
    final path = road.guide(plan);
    for (double d = 0; d < walked; d += 8) {
      if (record.point(d).distance(path.point(d * road.meters / walked)) > 18) {
        return report(
          'Traversée non vérifiée. Le retour ne suit pas les points enregistrés.',
        );
      }
    }
    return report(null, road);
  }
  return report('Aucun embranchement vérifié sur cette portion de trace.');
}
