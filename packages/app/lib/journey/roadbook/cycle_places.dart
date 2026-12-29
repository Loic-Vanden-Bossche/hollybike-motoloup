import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../navigation/guide_route.dart';
import 'roadbook_service.dart';
import 'club_places_service.dart';

typedef CyclePlaceData = Map<String, dynamic>;
const cyclePlaceNames = {
  'water': 'Eau',
  'pump': 'Pompe',
  'workshop': 'Atelier',
  'stay': 'Hébergement',
  'shelter': 'Abri',
  'charging': 'Recharge',
  'parking': 'Stationnement',
  'food': 'Repas',
  'picnic': 'Pique-nique',
};

List<CyclePlaceData> _locations(Map data) {
  if (data['locations'] is! List) {
    throw const FormatException('Adresses indisponibles');
  }
  return [
    for (final p in data['locations'] as List)
      if (p is CyclePlaceData && cyclePlaceNames.containsKey(p['category'])) p,
  ];
}

Future<List<CyclePlaceData>> fetchCyclePlaces(
  Future<CyclePlaceData> Function(String, [Object?]) api,
) async => _locations(await api('/places/locations'));

typedef CycleStop = ({
  Location point,
  Location entry,
  double meters,
  double gap,
  CyclePlaceData place,
});

List<CycleStop> rankCyclePlaces(
  (List<List<double>>, List<CyclePlaceData>) input,
) {
  final (raw, places) = input;
  final track = <List<double>>[];
  Location? last;
  double length = 0;
  for (final p in raw) {
    final loc = Location.read(p);
    if (last != null) {
      final d = last.distance(loc);
      if (d < .1) continue;
      length += d;
    }
    track.add([loc.x, loc.y, length]);
    last = loc;
  }
  if (track.length < 2) return [];
  final route = GuideRoute.read({'points': track});
  final stops = <CycleStop>[];
  for (final place in places) {
    if (place['point'] is! List ||
        place['name'] is! String ||
        !cyclePlaceNames.containsKey(place['category'])) {
      continue;
    }
    final loc = Location.read(place['point']);
    final match = route.nearest(loc);
    if (match.gap <= 3000) {
      stops.add((
        point: loc,
        entry: route.point(match.at),
        meters: match.at,
        gap: match.gap,
        place: place,
      ));
    }
  }
  return stops..sort((a, b) => a.meters.compareTo(b.meters));
}

Future<void> openCyclePlaces(
  BuildContext context,
  List<List<double>> path, {
  List<CyclePlaceData>? saved,
  String activity = 'leisure',
  double? kph,
}) async {
  final session = context.read<AuthBloc>().state.authSession?.key;
  if (session == null || activity == 'moto') return;
  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => _CyclePlaces(session, path, saved, activity, kph),
    ),
  );
}

class _CyclePlaces extends StatefulWidget {
  final SessionKey session;
  final List<List<double>> path;
  final List<CyclePlaceData>? saved;
  final String activity;
  final double? kph;
  const _CyclePlaces(
    this.session,
    this.path,
    this.saved,
    this.activity,
    this.kph,
  );
  @override
  State<_CyclePlaces> createState() => _CyclePlacesState();
}

class _CyclePlacesState extends State<_CyclePlaces> {
  late final _client = context.read<DioClient>();
  late final _locationsApi = ClubPlacesService(_client, widget.session);
  late final _router = RoadbookService(_client, widget.session, 0, null);
  late Future<List<CycleStop>> _query = _load();
  String? _category;
  final _costs = <int, String>{};
  int? _busy;
  Future<List<CycleStop>> _load() async {
    final points =
        widget.saved ??
        _locations(await _locationsApi.perform({'op': 'locations'}) as Map);
    return compute(rankCyclePlaces, (widget.path, points));
  }

  @override
  void dispose() {
    _router.close();
    _locationsApi.close();
    super.dispose();
  }

  Future<void> _detour(CycleStop stop) async {
    final id = stop.place['id'] as int;
    if (_busy != null) return;
    setState(() => _busy = id);
    String summary;
    try {
      int seconds = 0;
      int? ascent = 0;
      for (final (start, end) in [
        (stop.entry, stop.point),
        (stop.point, stop.entry),
      ]) {
        final leg = await _router.route({
          'activity': widget.activity,
          'profile': 'fast',
          'variant': 'direct',
          'kph': ?widget.kph,
          'avoidHighways': true,
          'avoidTolls': true,
          'start': start.coordinates,
          'end': end.coordinates,
        });
        if (!mounted) return;
        final shape = leg['shape'], cycle = leg['cycle'];
        if (cycle is! Map ||
            shape is! List ||
            shape.length < 2 ||
            Location.read(shape.first).distance(start) > 50 ||
            Location.read(shape.last).distance(end) > 50) {
          throw const FormatException();
        }
        seconds += leg['seconds'] as int;
        final gain = cycle['ascent'];
        ascent = gain is int && ascent != null ? ascent + gain : null;
      }
      summary =
          'Aller-retour estimé · ${(seconds / 60).ceil()} min · ${ascent == null ? "dénivelé inconnu" : "+$ascent m"}';
    } catch (_) {
      summary = 'Liaison indisponible. Essayez un autre lieu.';
    }
    if (mounted) {
      setState(() {
        _costs[id] = summary;
        _busy = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => BlocListener<AuthBloc, AuthState>(
    listenWhen: (_, s) => s.authSession?.key != widget.session,
    listener: (ctx, _) => Navigator.of(ctx).maybePop(),
    child: EventWorkspace(
      title: 'Ravitaillement vélo',
      body: FutureBuilder<List<CycleStop>>(
        future: _query,
        builder: (ctx, state) {
          if (state.hasError) {
            return Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _query = _load()),
                icon: const Icon(Icons.refresh),
                label: const Text('Adresses indisponibles · Réessayer'),
              ),
            );
          }
          if (!state.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final shown = state.requireData
              .where(
                (p) => _category == null || p.place['category'] == _category,
              )
              .toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.saved == null
                    ? 'Adresses du club à moins de 3 km du tracé'
                    : 'Adresses téléchargées · hors connexion',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                children: [
                  for (final f in cyclePlaceNames.entries)
                    FilterChip(
                      label: Text(f.value),
                      selected: f.key == _category,
                      onSelected: (on) =>
                          setState(() => _category = on ? f.key : null),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (shown.isEmpty)
                const Text('Aucun point enregistré dans cette zone.')
              else ...[
                Semantics(
                  label:
                      'Tracé et ${shown.length} lieux. Liste dans le sens du trajet ci-dessous.',
                  image: true,
                  child: EventPanel(
                    child: SizedBox(
                      height: 156,
                      child: CustomPaint(
                        painter: _StopsPainter(
                          widget.path,
                          shown,
                          Theme.of(context).colorScheme,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.saved == null
                      ? 'Écarts à vol d’oiseau. Le calcul du détour envoie les deux points au moteur vélo via le serveur du club.'
                      : 'Écarts à vol d’oiseau. Le calcul du détour demande une connexion.',
                ),
              ],
              for (final (i, stop) in shown.indexed) _tile(stop, i + 1),
            ],
          );
        },
      ),
    ),
  );
  Widget _tile(CycleStop stop, int index) {
    final p = stop.place;
    final date = p['verified'];
    final verified = date is int
        ? 'Vérifié le ${DateFormat('dd/MM/yyyy').format(DateTime.fromMillisecondsSinceEpoch(date))}'
        : 'Non vérifié';
    final id = p['id'] as int;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: EventPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$index · ${p['name']}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${cyclePlaceNames[p['category']]} · km ${(stop.meters / 1000).toStringAsFixed(1).replaceFirst('.', ',')} · écart ${stop.gap.round()} m',
            ),
            for (final v in [p['address'], p['hours']])
              if (v is String && v.isNotEmpty) Text(v),
            Text(verified),
            if (stop.gap < 20)
              const Text('Sur le tracé · accès à vérifier')
            else if (widget.saved == null)
              TextButton(
                onPressed: _busy == null ? () => _detour(stop) : null,
                child: Text(
                  _busy == id ? 'Calcul…' : 'Calculer le détour vélo',
                ),
              ),
            if (_costs[id] != null) Text(_costs[id]!),
          ],
        ),
      ),
    );
  }
}

class _StopsPainter extends CustomPainter {
  final List<List<double>> route;
  final List<CycleStop> points;
  final ColorScheme colors;
  _StopsPainter(this.route, this.points, this.colors);
  @override
  void paint(Canvas canvas, Size size) {
    if (route.length < 2 || size.isEmpty) return;
    final origin = Location.read(route.first);
    Offset project(Location p) =>
        Offset((p.x - origin.x) * origin.eastScale, (origin.y - p.y) * 111195);
    final track = [for (final p in route) project(Location.read(p))];
    final markers = [for (final p in points) project(p.point)];
    var bounds = Rect.fromPoints(Offset.zero, Offset.zero);
    for (final p in [...track, ...markers]) {
      bounds = bounds.expandToInclude(Rect.fromPoints(p, p));
    }
    final scale = math.min(
      (size.width - 28) / math.max(1, bounds.width),
      (size.height - 28) / math.max(1, bounds.height),
    );
    Offset pos(Offset p) =>
        size.center(Offset.zero) + (p - bounds.center) * scale;
    canvas.drawPath(
      Path()..addPolygon(track.map(pos).toList(), false),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = colors.secondary,
    );
    for (final (i, p) in markers.indexed) {
      canvas.drawCircle(pos(p), 11, Paint()..color = colors.onPrimary);
      final text = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: TextStyle(color: colors.primary, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, pos(p) - text.size.center(Offset.zero));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_StopsPainter old) =>
      old.points != points || old.route != route || old.colors != colors;
}
