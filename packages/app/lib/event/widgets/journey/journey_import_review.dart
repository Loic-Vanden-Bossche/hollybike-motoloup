import 'dart:io';

import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/journey/utils/get_journey_file_and_upload_to_event.dart';
import 'package:hollybike/journey/utils/journey_import_trace.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

class JourneyImportReview extends StatefulWidget {
  const JourneyImportReview({
    super.key,
    required this.initial,
    required this.eventName,
    this.pick = getJourneyFile,
    this.load = JourneyImportTrace.load,
  });

  final File initial;
  final String eventName;
  final Future<File?> Function() pick;
  final Future<JourneyImportTrace> Function(File) load;

  @override
  State<JourneyImportReview> createState() => _JourneyImportReviewState();
}

class _JourneyImportReviewState extends State<JourneyImportReview> {
  late File _file = widget.initial;
  JourneyImportTrace? _trace;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read({bool change = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (change) {
        final next = await widget.pick();
        if (!mounted || next == null) return;
        setState(() {
          _file = next;
          _trace = null;
          _error = null;
        });
      }
      final data = await widget.load(_file);
      if (mounted) setState(() => _trace = data);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormatException && e.source == null ? e.message : 'Lecture impossible. Choisissez un fichier GPX ou GeoJSON valide.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _coordinates(List<double> point) =>
      '${point[1].toStringAsFixed(5)}°, ${point[0].toStringAsFixed(5)}°';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final trace = _trace;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RideSheetHeader(
            title: 'Vérifier le parcours',
            subtitle: 'Sortie · ${widget.eventName}',
            icon: Icons.route_rounded,
          ),
          Text(path.basename(_file.path), style: theme.textTheme.titleSmall),
          const SizedBox(height: 12),
          if (_busy)
            const LinearProgressIndicator(semanticsLabel: 'Lecture du fichier'),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Text(_error!, style: TextStyle(color: colors.error)),
            ),
          if (trace != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: 190,
                child: RoutePreview(lines: trace.lines, cacheOnly: true),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              MinimalJourney.getDistanceLabel(trace.meters),
              style: theme.textTheme.titleLarge?.copyWith(
                color: colors.secondary,
              ),
            ),
            const SizedBox(height: 6),
            Text('Départ · ${_coordinates(trace.lines.first.first)}'),
            Text('Arrivée · ${_coordinates(trace.lines.last.last)}'),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: trace == null || _busy
                ? null
                : () => Navigator.pop(context, _file),
            icon: const Icon(Icons.file_upload_outlined),
            label: const Text(
              'Ajouter à la sortie',
              textAlign: TextAlign.center,
            ),
          ),
          TextButton.icon(
            onPressed: _busy ? null : () => _read(change: true),
            icon: const Icon(Icons.folder_open_rounded),
            label: const Text(
              'Changer de fichier',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
