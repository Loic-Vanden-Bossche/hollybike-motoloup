import 'dart:async';

import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/solo/solo_report.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/solo/solo_trace.dart' show soloDuration;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'cycle_profile.dart';

class CycleMotion extends StatefulWidget {
  final SoloRide ride;
  final SoloReport report;
  final OfflineLibrary library;
  const CycleMotion({
    super.key,
    required this.ride,
    required this.report,
    required this.library,
  });
  @override
  State<CycleMotion> createState() => _CycleMotionState();
}

class _CycleMotionState extends State<CycleMotion> {
  late SoloReport report = widget.report;
  late CycleProfile cycle = widget.ride.cycle!;
  bool busy = false;
  String? error;

  Future<void> _update(List<CycleInterval> intervals) async {
    if (busy ||
        widget.library.closed ||
        !widget.library.soloRides.contains(widget.ride)) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final profile = cycle.withIntervals(intervals);
      await widget.ride.correct(profile);
      cycle = profile;
      if (widget.library.privateSync case final sync?) {
        sync.generation++;
        unawaited(sync.refresh(dirty: true));
      }
      report = await SoloReport.load(widget.ride);
    } catch (_) {
      error = 'Impossible d’actualiser le bilan. Vérifiez le stockage.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _edit() async {
    final result = await Navigator.push<CycleInterval>(
      context,
      MaterialPageRoute(builder: (_) => _Interval(report)),
    );
    if (result != null && mounted) await _update([...cycle.walking, result]);
  }

  @override
  Widget build(BuildContext context) {
    final stats = report.movement;
    final times = DateFormat('dd/MM HH:mm:ss');
    String stamp(int t) => times.format(DateTime.fromMillisecondsSinceEpoch(t));
    return EventWorkspace(
      title: 'Bilan vélo',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.ride.name, style: Theme.of(context).textTheme.titleLarge),
          Text(cycle.summary),
          const SizedBox(height: 12),
          EventPanel(
            child: Column(
              spacing: 10,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const EventSectionTitle('Temps en mouvement'),
                Text(soloDuration(stats['moving'] ?? 0)),
                for (final e in {
                  ...movementLabels,
                  'slow': 'Dont pédalage lent',
                  'stopped': 'Arrêt',
                  'unknown': 'Sans mesure',
                }.entries)
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 10,
                    children: [
                      Text(e.value),
                      Text(soloDuration(stats[e.key] ?? 0)),
                    ],
                  ),
                const Text(
                  'Les passages lents peuvent correspondre à une montée ou à de la marche. Corrigez la portion concernée. Les coupures GPS restent sans mesure.',
                ),
                OutlinedButton.icon(
                  onPressed: busy || cycle.walking.length >= 100 ? null : _edit,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Corriger une portion'),
                ),
              ],
            ),
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (busy) const LinearProgressIndicator(),
          for (final (index, segment)
              in cycle.walking.indexed.toList().reversed)
            ListTile(
              title: Text(movementLabels[segment.mode]!),
              subtitle: Text('${stamp(segment.from)} – ${stamp(segment.to)}'),
              trailing: IconButton(
                tooltip: 'Annuler la correction',
                onPressed: busy
                    ? null
                    : () => _update([...cycle.walking]..removeAt(index)),
                icon: const Icon(Icons.undo),
              ),
            ),
        ],
      ),
    );
  }
}

class _Interval extends StatefulWidget {
  final SoloReport report;
  const _Interval(this.report);
  @override
  State<_Interval> createState() => _IntervalState();
}

class _IntervalState extends State<_Interval> {
  int first = 0;
  late int last = widget.report.times.length - 1;
  String mode = 'walk';
  final clock = DateFormat('dd/MM HH:mm:ss');
  String stamp(int index) => clock.format(
    DateTime.fromMillisecondsSinceEpoch(widget.report.times[index]),
  );

  void _move(bool begin, int index) => setState(() {
    if (begin) {
      first = index.clamp(0, last - 1);
    } else {
      last = index.clamp(first + 1, widget.report.times.length - 1);
    }
  });

  Future<void> _time(bool begin) async {
    final form = GlobalKey<FormState>();
    final values = widget.report.times;
    int? index;
    final result = await showDialog<int>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(begin ? 'Début de portion' : 'Fin de portion'),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            initialValue: stamp(begin ? first : last),
            decoration: const InputDecoration(
              labelText: 'Jour/mois heure:minute:seconde',
              helperText: 'Point GPS le plus proche',
            ),
            validator: (input) {
              final firstTime = values[begin ? 0 : first + 1];
              final lastTime = values[begin ? last - 1 : values.length - 1];
              final firstYear = DateTime.fromMillisecondsSinceEpoch(firstTime)
                  .year;
              for (final year in {
                firstYear,
                DateTime.fromMillisecondsSinceEpoch(lastTime).year,
              }) {
                final at = DateFormat('yyyy dd/MM HH:mm:ss')
                    .tryParseStrict('$year ${input?.trim()}')
                    ?.millisecondsSinceEpoch;
                if (at == null || at + 999 < firstTime || at > lastTime) {
                  continue;
                }
                index = begin ? 0 : first + 1;
                for (
                  int i = index! + 1;
                  i <= (begin ? last - 1 : values.length - 1);
                  i++
                ) {
                  if ((values[i] - at).abs() < (values[index!] - at).abs()) {
                    index = i;
                  }
                }
                return null;
              }
              return 'Indiquez un horaire dans la portion.';
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(dialog, index);
            },
            child: const Text('Appliquer'),
          ),
        ],
      ),
    );
    if (mounted && result != null) _move(begin, result);
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report, times = report.times;
    final lines = <List<List<double>>>[];
    var start = first;
    var duration = 0;
    for (int i = first + 1; i <= last; i++) {
      final dt = times[i] - times[i - 1];
      if (report.gaps.contains(i)) {
        if (i - start > 1) lines.add(report.path.sublist(start, i));
        start = i;
      } else {
        duration += dt;
      }
    }
    if (last > start) lines.add(report.path.sublist(start, last + 1));
    return EventWorkspace(
      title: 'Corriger une portion',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (lines.isNotEmpty)
            SizedBox(
              height: 186,
              child: RoutePreview(lines: lines, cacheOnly: true),
            )
          else
            const Text('Aucun déplacement mesuré dans cette portion.'),
          const SizedBox(height: 16),
          for (final begin in [true, false]) ...[
            TextButton.icon(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _time(begin),
              label: Text(
                '${begin ? 'Début' : 'Fin'} · ${stamp(begin ? first : last)}',
              ),
            ),
            Slider(
              value: (begin ? first : last).toDouble(),
              max: (times.length - 1).toDouble(),
              divisions: times.length - 1,
              semanticFormatterCallback: (v) => stamp(v.round()),
              onChanged: (v) => _move(begin, v.round()),
            ),
          ],
          Wrap(
            spacing: 8,
            children: [
              for (final e in movementLabels.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: mode == e.key,
                  onSelected: (_) => setState(() => mode = e.key),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Portion · ${soloDuration(duration ~/ 1000)} hors coupures. Les points GPS sont conservés. Une correction plus récente prévaut en cas de chevauchement.',
          ),
          FilledButton(
            onPressed: duration == 0
                ? null
                : () => Navigator.pop<CycleInterval>(context, (
                    from: times[first],
                    to: times[last],
                    mode: mode,
                  )),
            child: const Text('Appliquer la correction'),
          ),
        ],
      ),
    );
  }
}
