import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../preview/route_preview.dart';
import 'models.dart';

Future<DateTime?> pickMoment(
  BuildContext context,
  DateTime initial, {
  bool withDate = true,
}) async {
  final date = withDate
      ? await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: DateTime(initial.year - 1),
          lastDate: DateTime(initial.year + 2),
        )
      : initial;
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

class SlotRoute {
  final String name;
  final List<Point> shape;
  final int seconds, pause;
  final List<Json> stops;
  const SlotRoute(
    this.name,
    this.shape,
    this.seconds,
    this.pause, {
    this.stops = const [],
  });

  Json body() {
    final length = shape.length;
    return {
      'name': name.length > 60 ? name.substring(0, 60) : name,
      'shape': length <= 30000
          ? shape
          : [
              for (var i = 0; i < 30000; i++)
                shape[(i * (length - 1) / 29999).round()],
            ],
      'seconds': seconds,
      'pause': pause,
      if (stops.isNotEmpty) 'stops': stops,
    };
  }

  factory SlotRoute.fromPlan(SoloPlan plan) => SlotRoute(
    plan.title,
    plan.path,
    plan.seconds,
    plan.analysis?['pause'] ?? 0,
  );
}

void openSlots(
  BuildContext context,
  OfflineLibrary library,
  List<SlotRoute> routes,
  DateTime departure,
) {
  Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => SlotComparison(
        library: library,
        routes: routes,
        departure: departure,
      ),
    ),
  );
}

class WeatherSlotButton extends StatelessWidget {
  final Json plan;
  const WeatherSlotButton({super.key, required this.plan});

  String? _summary(int stage) {
    final stops = (plan['stops'] as List).where((p) => p['stage'] == stage);
    if (stops.isEmpty) return null;
    final start = (plan['start'] as int) * 1000;
    final first = stops.first, last = stops.last;
    final meters = last['at'] as num?;
    return [
      timeLabel(start + (first['seconds'] as int) * 1000, reference: start),
      if (meters != null && meters > 0) kilometers(meters.round()),
      if (first['name'] != null &&
          last['name'] != null &&
          first['name'] != last['name'])
        '${first['name']} → ${last['name']}',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final library = context.read<OfflineLibrary?>();
    final lines = plan['lines'];
    if (library == null || lines is! List || lines.isEmpty) {
      return const SizedBox.shrink();
    }
    return OutlinedButton.icon(
      onPressed: () async {
        final stage = lines.length == 1
            ? 0
            : await showRideSheet<int>(
                context: context,
                builder: (sheet) => ListView(
                  shrinkWrap: true,
                  children: [
                    const RideSheetHeader(
                      title: 'Choisir une étape',
                      icon: Icons.schedule_rounded,
                      subtitle: 'Comparez les créneaux météo pour une seule étape du parcours.',
                    ),
                    for (var i = 0; i < lines.length; i++)
                      RideSheetOption(
                        title: 'Étape ${i + 1}',
                        subtitle: _summary(i),
                        icon: Icons.route_outlined,
                        onTap: () => Navigator.pop(sheet, i),
                      ),
                  ],
                ),
              );
        if (stage == null || !context.mounted || library.closed) return;
        final stops = (plan['stops'] as List)
            .where((p) => p['stage'] == stage)
            .toList();
        final points = (lines[stage] as List)
            .map(coordinates)
            .nonNulls
            .toList();
        if (stops.length < 2 || points.length < 2) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Cette étape ne contient pas assez de repères.'),
            ),
          );
          return;
        }
        final breaks = <Json>[
          for (final p in stops)
            if ((p['pause'] ?? 0) > 0)
              {'meters': (p['at'] as num).round(), 'pause': p['pause']},
        ];
        final pause = breaks.fold<int>(
          0,
          (total, b) => total + (b['pause'] as int),
        );
        final seconds =
            stops.last['seconds'] - stops.first['seconds'] - pause * 60;
        final route = SlotRoute(
          lines.length == 1 ? plan['title'] : 'Étape ${stage + 1}',
          points,
          seconds > 0
              ? seconds
              : stops.last['seconds'] - stops.first['seconds'],
          pause,
          stops: breaks,
        );
        openSlots(
          context,
          library,
          [route],
          DateTime.fromMillisecondsSinceEpoch(
            (plan['start'] + stops.first['seconds']) * 1000,
          ),
        );
      },
      icon: const Icon(Icons.schedule_rounded),
      label: const Text('Comparer les créneaux'),
    );
  }
}

class SlotComparison extends StatefulWidget {
  final OfflineLibrary library;
  final List<SlotRoute> routes;
  final DateTime departure;
  const SlotComparison({
    super.key,
    required this.library,
    required this.routes,
    required this.departure,
  });
  @override
  State<SlotComparison> createState() => _SlotComparisonState();
}

class _SlotComparisonState extends State<SlotComparison> {
  late final _departures = [
    for (final h in [0, 1, 2])
      widget.departure.add(Duration(hours: h)).millisecondsSinceEpoch,
  ];
  late int _departure = _departures.first;
  int _revision = 0;
  bool _busy = false;
  String? _error;
  Json? _data;
  Future<void> _run(int departure) async {
    final revision = ++_revision;
    setState(() {
      _busy = true;
      _departure = departure;
      _error = null;
      _data = null;
    });
    try {
      final result = await widget.library.api('/roadbooks/slots', {
        'routes': [for (final r in widget.routes) r.body()],
        'departures': [departure],
      });
      if (!mounted || widget.library.closed || revision != _revision) return;
      if (result['slots'] is! List || result['checked'] is! int) {
        throw const FormatException('Non couvert');
      }
      _data = result;
    } catch (error) {
      if (mounted && revision == _revision) _error = loopIssue(error);
    } finally {
      if (mounted && revision == _revision) setState(() => _busy = false);
    }
  }

  Widget _route(int index, SlotRoute route, Json data) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final slot = (data['slots'] as List)
        .where((s) => s['route'] == index && s['departure'] == _departure)
        .firstOrNull;
    final samples = slot?['samples'] as List? ?? const [];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: EventPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 9,
          children: [
            Text(route.name, style: theme.textTheme.titleMedium),
            if (slot?['arrival'] is int)
              Text(
                'Arrivée estimée à ${timeLabel(slot['arrival'], reference: _departure)}',
              ),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 138,
                child: RoutePreview(lines: [route.shape]),
              ),
            ),
            if (samples.isEmpty) const Text('Non couvert'),
            for (final row in samples) _sample(row, c, theme),
          ],
        ),
      ),
    );
  }

  Widget _sample(Json sample, ColorScheme c, ThemeData theme) {
    final wind = sample['wind'] as num?,
        rain = sample['rain'] as num?,
        gust = sample['gust'] as num?;
    final badge = sample['exposed'] == true;
    final details = [
      if (wind != null)
        wind.abs() < .5
            ? 'Vent faible'
            : 'Vent ${wind > 0 ? "de face" : "de dos"} · ${wind.abs().round()} km/h',
      if (gust != null) 'Rafales · ${gust.round()} km/h',
      if (rain != null)
        rain > 0
            ? 'Pluie · ${NumberFormat('0.#', 'fr_FR').format(rain)} mm'
            : 'Pas de pluie prévue',
      if (wind == null && gust == null && rain == null)
        'Non couvert'
      else if (wind == null || rain == null)
        '${wind == null ? "Vent" : "Pluie"} · Non couvert',
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          badge
              ? Icons.air_rounded
              : rain != null && rain > 0
              ? Icons.umbrella_outlined
              : Icons.schedule_rounded,
          color: badge ? c.tertiary : c.secondary,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${timeLabel(sample['at'], reference: _departure)} · ${kilometers(sample['meters'])}',
                style: theme.textTheme.titleSmall,
              ),
              if (badge)
                Text(
                  'Passage exposé',
                  style: TextStyle(
                    color: c.tertiary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              Text(details.join(' · ')),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return EventWorkspace(
      title: 'Créneaux météo',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Quel départ choisir ?', style: theme.textTheme.titleLarge),
          const Text(
            'Simulation privée, sans changement du programme ni des images du radar. Horaires locaux du téléphone.',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final d in _departures)
                ChoiceChip(
                  label: Text(timeLabel(d, reference: _departures.first)),
                  selected: d == _departure,
                  onSelected: (_) {
                    setState(() {
                      _departure = d;
                      _revision++;
                      _data = null;
                      _error = null;
                      _busy = false;
                    });
                  },
                ),
              ActionChip(
                avatar: const Icon(Icons.edit_calendar_rounded),
                label: const Text('Autre heure'),
                onPressed: () async {
                  final at = await pickMoment(
                    context,
                    DateTime.fromMillisecondsSinceEpoch(_departure),
                  );
                  if (!mounted || at == null) return;
                  setState(() {
                    _departure = at.millisecondsSinceEpoch;
                    if (_departures.length == 4) _departures.removeLast();
                    if (!_departures.contains(_departure)) {
                      _departures.add(_departure);
                    }
                    _revision++;
                    _busy = false;
                    _data = null;
                    _error = null;
                  });
                },
              ),
            ],
          ),
          Text(
            DateFormat(
              'EEE d MMM · HH:mm',
              'fr_FR',
            ).format(DateTime.fromMillisecondsSinceEpoch(_departure)),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.cloud_outlined),
            label: const Text('Simuler cet horaire'),
            onPressed: _busy ? null : () => _run(_departure),
          ),
          const SizedBox(height: 10),
          const Text(
            'Le serveur reçoit les tracés et interroge Open-Meteo avec quelques points arrondis.',
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          if (_data case final result?) ...[
            Text(
              'Consulté le ${DateFormat("dd/MM à HH:mm", "fr_FR").format(DateTime.fromMillisecondsSinceEpoch(result['checked']))}',
            ),
            for (final (i, route) in widget.routes.indexed)
              _route(i, route, result),
          ],
        ],
      ),
    );
  }
}
