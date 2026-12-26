import 'package:hollybike/fuel/fuel_selection.dart';

import 'guide_conditions.dart';
import 'guide_route.dart';

/// A local splice with two distance scales. The GPS follows [route] through
/// the pump. At [resume] it is back at [selection.exit] on the saved plan.
class GuideDetour {
  final GuideRoute route;
  final FuelSelection selection;
  final double resume, pump;
  double get shift => resume - selection.exit;

  GuideDetour._(this.route, this.selection, this.resume, this.pump);

  Map<String, Object> checkpoint() => {
    'route': route.checkpoint(),
    'pump': pump,
    'resume': resume,
    'entry': selection.entry,
    'exit': selection.exit,
    'name': selection.name,
    'point': selection.point,
  };

  factory GuideDetour.restore(Map data) => GuideDetour._(
    GuideRoute.restore(data['route']),
    FuelSelection(
      name: data['name'],
      point: data['point'],
      entry: data['entry'],
      exit: data['exit'],
      route: const {},
    ),
    data['resume'],
    data['pump'],
  );

  /// Run off the UI isolate. Reuse the two legs that the rider previewed,
  /// including their actual return road, without requesting another route.
  static GuideDetour prepare((GuideRoute, FuelSelection) input) {
    final (plan, choice) = input;
    final from = choice.entry, to = choice.exit, leg = choice.route;
    const invalid = FormatException(
      'Le détour ne rejoint pas le tracé. Choisissez une autre station.',
    );
    final coords = leg['shape'], seconds = leg['seconds'];
    final meters = leg['meters'], access = leg['toPumpMeters'];
    if (!from.isFinite ||
        !to.isFinite ||
        from < 0 ||
        to > plan.length ||
        to <= from ||
        to - from > 3001 ||
        coords is! List ||
        coords.length < 2 ||
        coords.length > 30000 ||
        seconds is! int ||
        seconds <= 0 ||
        meters is! int ||
        meters <= 0 ||
        meters > 100000 ||
        access is! int ||
        access <= 0 ||
        access >= meters ||
        leg['extraSeconds'] is! int ||
        leg['extraMeters'] is! int) {
      throw invalid;
    }
    if (plan.checkpoints.any((s) => s.at > from && s.at < to)) {
      throw const FormatException(
        'Ce détour sauterait une étape du trajet. Choisissez une autre station.',
      );
    }
    final start = plan.point(from), end = plan.point(to);
    if (Location.read(coords.first).distance(start) > 30 ||
        Location.read(coords.last).distance(end) > 30) {
      throw invalid;
    }
    final path = <Location>[start];
    final distances = <double>[0];
    for (var i = 1; i < coords.length; i++) {
      final point = i == coords.length - 1 ? end : Location.read(coords[i]);
      final d = path.last.distance(point);
      if (d < .001) continue;
      path.add(point);
      distances.add(distances.last + d);
    }
    final length = distances.last;
    if (length <= 0 || (length - meters).abs() > 60 + meters * .1) {
      throw invalid;
    }
    final replacement = GuideRoute.read({
      'points': [
        for (final (i, p) in path.indexed) [...p.coordinates, distances[i]],
      ],
    });
    final stop = replacement.nearest(
      Location.read(choice.point),
      near: length * access / meters,
      window: 220,
    );
    if (stop.gap > 200 || stop.at < 1 || length - stop.at < 1) throw invalid;

    final pump = from + stop.at, resume = from + length, shift = resume - to;
    final before = guideSeconds(plan, 0, from);
    final departure =
        before +
        60 *
            (plan.checkpoints.where((s) => s.at == from).firstOrNull?.pause ??
                0);
    final timeShift = departure + seconds - guideSeconds(plan, 0, to);
    Map<String, dynamic> checkpoint(GuideStop s, bool after) => {
      'meters': s.at + (after ? shift : 0),
      'name': s.name,
      'kind': s.kind,
      'pause': s.pause,
      if (s.seconds != null) 'arrival': s.seconds! + (after ? timeShift : 0),
    };

    final route = GuideRoute.read({
      'points': [
        for (var i = 0; i < plan.path.length && plan.distances[i] < from; i++)
          [...plan.path[i].coordinates, plan.distances[i]],
        for (final (i, p) in path.indexed)
          [...p.coordinates, from + distances[i]],
        for (var i = plan.segment(to) + 1; i < plan.path.length; i++)
          if (plan.distances[i] > to)
            [...plan.path[i].coordinates, plan.distances[i] + shift],
      ],
      'navigation': {
        'avoidHighways': plan.avoidHighways,
        'avoidTolls': plan.avoidTolls,
        'marks': [
          for (final cue in plan.cues)
            if (!cue.estimated &&
                (cue.at < from || cue.at > to) &&
                cue.direction != Direction.finish)
              {
                'at': cue.at < from ? cue.at : cue.at + shift,
                'road': cue.road,
                'circle': cue.direction == Direction.circle,
              },
        ],
      },
      'schedule': [
        for (final s in plan.checkpoints)
          if (s.at <= from) checkpoint(s, false),
        if (from > 0) {'meters': from, 'arrival': before},
        {
          'meters': pump,
          'kind': 'fuel',
          'name': choice.name,
          'arrival': departure + (seconds * stop.at / length).round(),
        },
        if (!plan.checkpoints.any((s) => s.at == to))
          {'meters': resume, 'arrival': departure + seconds},
        for (final s in plan.checkpoints)
          if (s.at >= to) checkpoint(s, true),
      ],
    });
    return GuideDetour._(route, choice, resume, pump);
  }
}
