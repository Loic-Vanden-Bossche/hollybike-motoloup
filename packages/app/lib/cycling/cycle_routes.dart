import 'package:hollybike/theme/holly_theme.dart';

import 'dart:math' as math;

import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_trace.dart' show soloDuration;
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'cycle_profile.dart';
import 'cycle_surface.dart';

const cycleVariants = {
  'direct': 'Direct',
  'cycleways': 'Voies cyclables',
  'flat': 'Moins de montées',
};
const _terrainKinds = {
  'cycleway': 'Aménagement cyclable',
  'road': 'Route',
  'trail': 'Piste',
  'walk': 'À pied',
  'steps': 'Escaliers',
  'unknown': 'Inconnu',
};
const _surfaces = {
  'asphalt': 'asphalte',
  'paved': 'revêtement dur',
  'gravel': 'gravier',
  'dirt': 'terre',
  'ground': 'sol naturel',
  'unpaved': 'non revêtu',
  'unknown': 'sol inconnu',
};

/// A successful legacy car route is never a valid bicycle leg.
Future<SoloPlan> cycleRoute(
  Leg route,
  CycleProfile cycle,
  List<Point> stops,
  String name, {
  String variant = 'direct',
  int? targetKm,
}) async {
  final path = <Point>[];
  final heights = <double?>[];
  final marks = <Map<String, dynamic>>[], terrain = <Map<String, dynamic>>[];
  int meters = 0, seconds = 0;
  int? ascent = 0;
  double? lanes = 0;
  double known = 0;
  for (var i = 1; i < stops.length; i++) {
    final start = path.lastOrNull ?? stops.first;
    final end = targetKm != null && i == stops.length - 1
        ? path.first
        : stops[i];
    final data = await route({
      'start': start,
      'end': end,
      'profile': 'fast',
      'avoidTolls': true,
      'avoidHighways': true,
      'activity': cycle.activity,
      'variant': variant,
      'kph': cycle.kph,
      if (cycle.offroad) ...{
        'trailPercent': cycle.trailPercent,
        'technical': cycle.technical,
      },
    });
    final extra = data['cycle'];
    final shape = data['shape'];
    if (data['error'] != null ||
        shape is! List ||
        shape.length < 2 ||
        shape.length + path.length > 30002 ||
        extra is! Map ||
        extra['variant'] != variant ||
        data['meters'] is! int ||
        data['meters'] <= 0 ||
        data['seconds'] is! int ||
        data['seconds'] <= 0) {
      throw FormatException(
        'Portion $i · Calcul vélo indisponible. Déplacez un point ou importez un GPX.',
      );
    }
    final line = shape.map(coordinates).nonNulls.toList();
    if (line.length != shape.length ||
        metersBetween(line.first, start) > (path.isEmpty ? 151 : 5) ||
        metersBetween(line.last, end) >
            (targetKm != null && i == stops.length - 1 ? 5 : 151)) {
      throw FormatException(
        'Portion $i · La route vélo ne relie pas les deux points.',
      );
    }
    final offset = math.max(0, path.length - 1);
    for (final mark
        in (data['junctions'] as List? ?? const []).whereType<Map>()) {
      final index = mark['index'];
      if (index is int && index > 0 && index < line.length - 1) {
        marks.add({...mark, 'index': offset + index});
      }
    }
    for (final part
        in (extra['terrain'] as List? ?? const []).whereType<Map>()) {
      final a = part['from'], b = part['to'];
      if (a is int && b is int && a >= 0 && b > a && b < line.length) {
        terrain.add({...part, 'from': a + offset, 'to': b + offset});
      }
    }
    final levels = extra['elevations'];
    for (int j = path.isEmpty ? 0 : 1; j < line.length; j++) {
      final h = levels is List && levels.length == line.length
          ? levels[j]
          : null;
      heights.add(h is num && h.isFinite ? h.toDouble() : null);
    }
    path.addAll(line.skip(path.isEmpty ? 0 : 1));
    final length = data['meters'] as int;
    meters += length;
    seconds += data['seconds'] as int;
    final climb = extra['ascent'], percent = extra['cyclePercent'];
    ascent = ascent != null && climb is num ? ascent + climb.round() : null;
    lanes = lanes != null && percent is num ? lanes + percent * length : null;
    known += ((extra['knownPercent'] as num?) ?? 0) * length;
  }
  if (meters <= 0 ||
      targetKm != null &&
          (meters < targetKm * 500 || meters > targetKm * 1750)) {
    throw const FormatException(
      'Distance de boucle indisponible. Essayez une autre distance.',
    );
  }
  return SoloPlan(
    targetKm == null ? SoloMode.destination : SoloMode.loop,
    name,
    path,
    meters,
    seconds,
    cycle: cycle,
    junctions: marks,
    targetKm: targetKm,
    heights: heights,
    analysis: {
      'variant': variant,
      'terrain': terrain,
      'ascent': ?ascent,
      'knownPercent': (known / meters).round(),
      ...surfaceCoverage(path, terrain),
      if (lanes != null) 'cyclePercent': (lanes / meters).round(),
      'checked': DateTime.now().millisecondsSinceEpoch,
    },
  );
}

Future<List<SoloPlan>> cycleRoutes(
  Leg route,
  CycleProfile cycle,
  List<Point> stops,
  String name, {
  int? targetKm,
  bool Function()? active,
  void Function(String)? progress,
}) async {
  final results = <SoloPlan>[];
  FormatException? error;
  for (final v in cycleVariants.keys) {
    if (active?.call() == false) break;
    int leg = 0;
    try {
      final result = await cycleRoute(
        (request) {
          if (active?.call() == false) {
            throw const FormatException('Calcul interrompu.');
          }
          progress?.call(
            '${cycleVariants[v]} · portion ${++leg} sur ${stops.length - 1}',
          );
          return route(request);
        },
        cycle,
        stops,
        name,
        variant: v,
        targetKm: targetKm,
      );
      results.add(result);
    } on FormatException catch (e) {
      error ??= e;
    }
  }
  if (results.isEmpty) {
    throw error ?? const FormatException('Calcul vélo indisponible.');
  }
  return results;
}

/// Two short via legs, independent of the motorbike fuel catalogue.
List<Point> cycleLoop(Point start, int km, int direction) {
  final radius = km * 1000 / 4;
  Point target(double a) => [
    start.first +
        radius * math.sin(a) / (111195 * math.cos(start[1] * math.pi / 180)),
    start[1] + radius * math.cos(a) / 111195,
  ];
  final angle = direction * math.pi / 2;
  return [start, target(angle), target(angle + math.pi / 3), start];
}

int? cycleGain(SoloPlan plan) {
  if (plan.analysis?['ascent'] case final int value) return value;
  final heights = plan.heights;
  if (heights.isEmpty || heights.any((h) => h == null)) return null;
  double gain = 0;
  for (int i = 1; i < heights.length; i++) {
    gain += math.max(0, heights[i]! - heights[i - 1]!);
  }
  return gain.round();
}

String _title(Map p) => [
  _terrainKinds[p['kind']] ?? 'Inconnu',
  _surfaces[p['surface']] ?? p['surface'] ?? 'sol inconnu',
  technicalLabels[p['technical']] ?? 'technique inconnue',
].join(' · ');

class CycleRoutes extends StatefulWidget {
  final List<SoloPlan> choices;
  final ValueChanged<SoloPlan> onSelect;
  final SoloPlan selected;
  final ValueChanged<bool>? onPreview;
  const CycleRoutes({
    super.key,
    required this.choices,
    required this.onSelect,
    required this.selected,
    this.onPreview,
  });
  @override
  State<CycleRoutes> createState() => _CycleRoutesState();
}

class _CycleRoutesState extends State<CycleRoutes> {
  late SoloPlan plan = widget.selected;
  double fraction = 0;
  int? end;
  late List<double> meters = _distance();
  List<double> _distance() {
    final m = <double>[0];
    for (int i = 1; i < plan.path.length; i++) {
      m.add(m.last + metersBetween(plan.path[i - 1], plan.path[i]));
    }
    return m;
  }

  void _select(SoloPlan next) {
    plan = next;
    meters = _distance();
    end = null;
  }

  @override
  void didUpdateWidget(CycleRoutes old) {
    super.didUpdateWidget(old);
    if (widget.selected != old.selected) _select(widget.selected);
  }

  Future<void> _inspect(List<Map> parts) async {
    final selected = await showRideSheet<Map>(
      context: context,
      builder: (sheet) => ListView.builder(
        shrinkWrap: true,
        itemCount: parts.length + 1,
        itemBuilder: (_, i) {
          if (i == 0) {
            return const RideSheetHeader(
              title: 'Examiner les passages',
              subtitle: 'Les restrictions non renseignées restent à vérifier.',
            );
          }
          final part = parts[i - 1];
          return RideSheetOption(
            icon: Icons.terrain,
            title:
                '${kilometers(meters[part['from']].round())} · ${_title(part)}',
            subtitle: 'Jusqu’à ${kilometers(meters[part['to']].round())}',
            onTap: () => Navigator.pop(sheet, part),
          );
        },
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      fraction = selected['from'] / (plan.path.length - 1);
      end = selected['to'];
    });
  }

  @override
  Widget build(BuildContext context) {
    final meta = plan.analysis;
    final gpx = plan.mode == SoloMode.gpx;
    final gain = cycleGain(plan);
    final index = (fraction * (plan.path.length - 1)).round();
    final on = Theme.of(context).colorScheme;
    final parts = (meta?['terrain'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final segment = parts
        .where((p) => p['from'] <= index && index <= p['to'])
        .firstOrNull;
    final missing = cycleVariants.keys.where(
      (v) => !widget.choices.any((p) => p.analysis?['variant'] == v),
    );
    final selectedPath = plan.path.sublist(
      math.max(0, index - 1),
      math.min((end ?? index + 1) + 1, plan.path.length),
    );
    return EventPanel(
      child: Column(
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(plan.title, style: Theme.of(context).textTheme.titleMedium),
          if (!gpx)
            Wrap(
              spacing: 6,
              children: [
                for (final option in widget.choices)
                  ChoiceChip(
                    label: Text(
                      cycleVariants[option.analysis?['variant']] ??
                          'Parcours vélo',
                    ),
                    selected: plan == option,
                    onSelected: (_) {
                      setState(() => _select(option));
                      widget.onPreview?.call(option != widget.selected);
                    },
                  ),
              ],
            ),
          if (!gpx && meta?['deadline'] == null && missing.isNotEmpty)
            Text(
              'Indisponible · ${missing.map((v) => cycleVariants[v]).join(', ')}',
            ),
          SizedBox(
            height: 175,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: RoutePreview(
                cacheOnly: gpx,
                plan: end == null ? [plan.path] : const [],
                lines: [selectedPath],
              ),
            ),
          ),
          Text(
            '${kilometers(plan.meters)} · ${plan.seconds > 0 ? soloDuration(plan.seconds) : 'Durée inconnue'} · ${gain == null ? 'Montée inconnue' : '+$gain m'}',
          ),
          if (gpx)
            Text(
              'Accès à vérifier · estimation à ${cycleNumber(plan.cycle!.kph)} km/h. Départ au premier point.',
            ),
          if (plan.heights.any((h) => h != null))
            SizedBox(
              height: 50,
              child: CustomPaint(
                painter: _Relief(plan.heights, fraction, on.secondary),
              ),
            )
          else
            const Text('Altitudes indisponibles.'),
          if (!gpx) ...[
            Text(
              'Aménagements cyclables · ${meta?['cyclePercent'] == null ? 'inconnus' : '${meta!['cyclePercent']} %'} · Types de voie connus à ${meta?['knownPercent'] ?? 0} %',
            ),
            if (meta?['surfacePercent'] case final int coverage)
              Text('Revêtement documenté à $coverage %'),
            if (meta?['checked'] case final int stamp)
              Text(
                'Calcul du ${DateFormat('dd/MM à HH:mm').format(DateTime.fromMillisecondsSinceEpoch(stamp))}',
              ),
            if (parts.isNotEmpty)
              SizedBox(
                height: 14,
                child: CustomPaint(
                  painter: _Terrain(parts, plan.path.length, on),
                ),
              ),
            if (parts.isNotEmpty)
              Text(
                on.isClub
                    ? 'Uni · voie cyclable ou route. Points · piste ou marche. Hachures · inconnu.'
                    : 'Couleur · voie cyclable ou route. Orange · piste ou marche. Hachures · inconnu.',
              ),
          ],
          Slider(
            value: fraction,
            semanticFormatterCallback: (v) =>
                kilometers(meters[(v * (meters.length - 1)).round()].round()),
            onChanged: (v) => setState(() {
              fraction = v;
              end = null;
            }),
          ),
          Text(
            '${kilometers(meters[index].round())} · ${segment == null ? (gpx
                      ? plan.heights.elementAtOrNull(index) == null
                            ? 'Altitude inconnue'
                            : '${plan.heights[index]!.round()} m'
                      : 'Terrain inconnu') : _title(segment)}',
          ),
          if (parts.isNotEmpty)
            OutlinedButton(
              onPressed: () => _inspect(parts),
              child: const Text('Examiner les passages'),
            ),
          if (!gpx)
            FilledButton(
              onPressed: () => widget.onSelect(plan),
              child: Text(
                plan == widget.selected
                    ? 'Parcours retenu'
                    : 'Retenir ce parcours',
              ),
            ),
        ],
      ),
    );
  }
}

class _Relief extends CustomPainter {
  final List<double?> heights;
  final double fraction;
  final Color color;
  _Relief(this.heights, this.fraction, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final values = heights.nonNulls;
    if (values.isEmpty || heights.length < 2) return;
    final min = values.reduce(math.min), max = values.reduce(math.max);
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 2;
    Offset? last;
    for (final (i, h) in heights.indexed) {
      if (h == null) {
        last = null;
        continue;
      }
      final point = Offset(
        i * size.width / (heights.length - 1),
        size.height * (1 - (h - min) / math.max(1, max - min)),
      );
      if (last != null) canvas.drawLine(last, point, stroke);
      last = point;
    }
    canvas.drawLine(
      Offset(size.width * fraction, 0),
      Offset(size.width * fraction, size.height),
      stroke..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_Relief old) =>
      old.fraction != fraction || old.heights != heights || old.color != color;
}

class _Terrain extends CustomPainter {
  final List<Map> parts;
  final int length;
  final ColorScheme colors;
  _Terrain(this.parts, this.length, this.colors);
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()..color = colors.outline;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0), Offset(x + 5, size.height), stroke);
    }
    for (final p in parts) {
      if (p['kind'] == 'unknown' || p['surface'] == 'unknown') continue;
      final x = p['from'] * size.width / (length - 1),
          y = p['to'] * size.width / (length - 1);
      stroke.color = switch (p['kind']) {
        'cycleway' => colors.secondary,
        'road' => colors.onSurfaceVariant,
        _ => colors.tertiary,
      };
      canvas.drawRect(Rect.fromLTRB(x, 0, y, size.height), stroke);
      if (colors.isClub && p['kind'] != 'cycleway' && p['kind'] != 'road') {
        stroke.color = colors.onTertiary;
        for (double i = x + 2; i < y - 1; i += 6) {
          canvas.drawCircle(Offset(i, size.height / 2), 1.4, stroke);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Terrain old) =>
      old.parts != parts || old.colors != colors;
}
