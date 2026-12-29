import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/positions/background/recording_progress.dart';
import 'package:hollybike/profile/rider/atlas_sketch.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'journal_timeline.dart';
import 'journal_transfer.dart';
import 'library.dart';
import 'recording.dart';

/// The counters span the entire day. Only GPS discontinuities divide the map.
class JournalSummary extends StatefulWidget {
  final Recording log;
  final bool active;
  const JournalSummary({super.key, required this.log, required this.active});

  @override
  State<JournalSummary> createState() => _JournalSummaryState();
}

class _JournalSummaryState extends State<JournalSummary> {
  RecordingProgress progress = RecordingProgress();
  Map<String, Object>? totals;
  RiderAtlas? atlas;
  int shown = 0;

  @override
  void didUpdateWidget(JournalSummary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.log != oldWidget.log || widget.log.fixes.length < shown) {
      progress = RecordingProgress();
      totals = null;
      atlas = null;
      shown = 0;
    }
  }

  RiderAtlas _atlas(List<int> cuts) {
    final points = widget.log.fixes;
    final limits = [0, ...cuts, points.length];
    final stride = (points.length / 600).ceil().clamp(1, points.length);
    RoadPoint fix(int i) => (points[i][1] / 1e5, points[i][2] / 1e5);
    return RiderAtlas(
      traces: {
        1: [
          for (var n = 1; n < limits.length; n++)
            if (limits[n] - limits[n - 1] > 1)
              [
                for (var i = limits[n - 1]; i < limits[n] - 1; i += stride)
                  fix(i),
                fix(limits[n] - 1),
              ],
        ],
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final log = widget.log;
    if (log.fixes.length < 2) return const SizedBox.shrink();
    final cuts = log.gaps;
    if (shown != log.fixes.length) {
      totals = progress.take(log.fixes, breaks: cuts.toSet()) ?? totals;
      shown = log.fixes.length;
      atlas = null;
    }
    final km = (totals?['distance'] as num? ?? 0)
        .toStringAsFixed(1)
        .replaceFirst('.', ',');
    final elapsed = Duration(milliseconds: totals?['durationMs'] as int? ?? 0);
    final minutes = elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final sent = log.progress;
    if (!widget.active) atlas ??= _atlas(cuts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          '$km km · ${elapsed.inHours} h $minutes enregistrées',
          style: theme.textTheme.titleSmall,
        ),
        if (!widget.active && atlas!.lines.isNotEmpty)
          Semantics(
            label: 'Trace enregistrée · ${cuts.length} interruption(s)',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 144,
                child: AtlasSketch(atlas: atlas!, recording: 1, preview: true),
              ),
            ),
          ),
        if (cuts.isNotEmpty)
          JournalTimeline(
            gaps: [
              for (final i in cuts) (log.fixes[i - 1][0], log.fixes[i][0]),
            ],
          ),
        if (sent != null) ...[
          LinearProgressIndicator(
            borderRadius: BorderRadius.circular(8),
            value: sent.received / sent.total,
          ),
          Text(sent.label),
          if (sent.received == sent.total)
            const Text('Confirmation de la balade en attente.'),
        ],
      ],
    );
  }
}

Future<void> compareJournal(
  BuildContext context,
  OfflineLibrary library,
  Recording log,
) async {
  final current = library.compareJournal(log);
  await showRideSheet<void>(
    context: context,
    builder: (context) => SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const RideSheetHeader(
            title: 'Comparer les étapes',
            icon: Icons.route_outlined,
          ),
          const Text('Sur ce téléphone'),
          Text(
            '${log.name} · ${log.step == null ? "Sortie entière" : "Étape n° ${log.step}"}'
            '${log.meta['route'] == null ? "" : " · Parcours n° ${log.meta['route']}"}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const Text('Programme du club'),
          FutureBuilder<EventDetails>(
            future: current,
            builder: (context, snapshot) {
              if (snapshot.hasError || library.closed) {
                return const Text(
                  'Programme indisponible. Reconnectez-vous pour vérifier le parcours.',
                );
              }
              final details = snapshot.data;
              if (details == null) return const LinearProgressIndicator();
              final previous = details.journeySteps
                  .where((step) => step.id == log.step)
                  .firstOrNull;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  if (details.journeySteps.isEmpty) Text(details.event.name),
                  for (final s in details.journeySteps)
                    Text(
                      '${s.name ?? 'Étape ${s.position}'} · Étape n° ${s.id} · Parcours n° ${s.journeyId}',
                    ),
                  if (log.step != null && previous == null)
                    const Text('Cette étape a été retirée.')
                  else if (previous != null &&
                      log.meta['route'] != null &&
                      previous.journeyId != log.meta['route'])
                    const Text('Le parcours de cette étape a changé.')
                  else if (log.step == null && details.journeySteps.isNotEmpty)
                    const Text('Le club a découpé cette sortie en étapes.')
                  else
                    const Text(
                      'Vérifiez si un trajet existe déjà dans votre carnet.',
                    ),
                ],
              );
            },
          ),
          const Text(
            'Votre fichier reste sur ce téléphone. Il ne sera pas affecté à une autre étape.',
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Retour au journal'),
          ),
        ],
      ),
    ),
  );
}
