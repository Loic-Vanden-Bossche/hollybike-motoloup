import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../event/widgets/event_workspace.dart';
import '../../journey/navigation/guide_route.dart';
import '../../ui/widgets/modal/glass_confirmation_dialog.dart';
import '../../ui/widgets/modal/ride_sheet.dart';
import '../library.dart';
import '../pack.dart';
import '../rescue_space.dart';
import 'network.dart';
import 'preview.dart';

typedef CoverageIssue = ({String label, Location point});
typedef Coverage = ({
  int samples,
  int linked,
  int gaps,
  int mapGaps,
  List<CoverageIssue> issues,
});

bool _mapTile(Set<String> files, Location p) {
  final sin = math.sin(p.y * math.pi / 180);
  for (var z = 12; z >= 10; z--) {
    final n = 1 << z;
    final x = ((p.x + 180) * n / 360).floor() % n;
    final y = ((.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi)) * n)
        .floor();
    if (files.contains('v-$z-$x-$y')) return true;
  }
  return false;
}

Future<Coverage> testCoverage((RescueArea, String, Set<String>) input) async {
  final (area, dir, files) = input;
  final graph = (await readNetwork(dir))?.roads;
  final issues = <CoverageIssue>[];
  int samples = 0, linked = 0, gaps = 0, mapGaps = 0;
  for (final ref in area.references) {
    final plan = ref.route;
    bool lastMissing = false, lastMap = false;
    void warn(String label, double d, Location p) {
      if (issues.length < 80) {
        issues.add((
          label:
              '${ref.name} · ${(d / 1000).toStringAsFixed(1).replaceFirst('.', ',')} km · $label',
          point: p,
        ));
      }
    }

    for (double d = 0; d < plan.length + 100; d += 100) {
      final at = math.min(d, plan.length);
      final p = plan.point(at);
      final missing = graph == null || !graph.covers(p, plan.activity);
      final mapMissing = !_mapTile(files, p);
      if (missing && !lastMissing) {
        gaps++;
        warn('Recalcul indisponible', at, p);
      }
      if (mapMissing && !lastMap) {
        mapGaps++;
        warn('Fond manquant', at, p);
      }
      lastMissing = missing;
      lastMap = mapMissing;
    }
    if (graph == null || plan.length < 50) continue;
    // Simulate entering from a real nearby street, never an arbitrary point
    // displaced perpendicular to the reference line across a river.
    for (final fraction in [.18, .48, .78]) {
      samples++;
      final at = plan.length * fraction, point = plan.point(at);
      final end = plan.point(math.min(at + 350, plan.length));
      final approach = graph.approach(point, plan);
      if (approach != null && graph.route(approach, end, plan, {}) != null) {
        linked++;
      } else {
        warn('Écart non vérifié', at, point);
      }
    }
  }
  return (
    samples: samples,
    linked: linked,
    gaps: gaps,
    mapGaps: mapGaps,
    issues: issues,
  );
}

class CoverageCard extends StatefulWidget {
  final Pack pack;
  final OfflineLibrary library;
  const CoverageCard({super.key, required this.pack, required this.library});
  @override
  State<CoverageCard> createState() => _CoverageCardState();
}

class _CoverageCardState extends State<CoverageCard> {
  static const widths = {500: '500 m', 1500: '1,5 km', 3000: '3 km'};
  final _preview = GlobalKey();
  int width = 1500;
  int? free;
  NetworkInfo? info;
  RescueArea? area;
  Coverage? report;
  CoverageIssue? selected;
  String? task, problem;
  bool cancelled = false, open = false, removing = false;
  int run = 0;
  int sectors = 0;
  bool active(int token) =>
      mounted && !widget.library.closed && token == run && !cancelled;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CoverageCard old) {
    super.didUpdateWidget(old);
    if (old.pack != widget.pack) {
      run++;
      area = null;
      report = null;
      selected = null;
      info = null;
      problem = null;
      task = null;
      removing = false;
      _load();
    }
  }

  Future<void> _load() async {
    final token = ++run;
    cancelled = false;
    try {
      final copy = await NetworkInfo.read(widget.pack);
      final space = await rescueFreeBytes();
      if (!active(token)) return;
      setState(() {
        info = copy;
        free = space;
        width = copy?.width ?? width;
      });
      if (open) await _read();
    } catch (_) {
      if (active(token)) {
        setState(() => problem = 'Lecture de la copie impossible.');
      }
    }
  }

  Future<void> _read() async {
    if (task != null) return;
    final token = ++run;
    cancelled = false;
    setState(() {
      task = 'Lecture des parcours';
      problem = null;
    });
    try {
      final copy = await NetworkInfo.read(widget.pack);
      final space = await rescueFreeBytes();
      final data = await RescueArea.forPack(widget.pack);
      if (active(token)) {
        setState(() {
          if (info?.saved != copy?.saved || info?.version != copy?.version) {
            report = null;
            selected = null;
          }
          info = copy;
          free = space;
          if (area == null) width = copy?.width ?? width;
          area = data;
          sectors = data.cells(width).length;
        });
      }
    } catch (_) {
      if (active(token)) {
        setState(() {
          area = null;
          report = null;
          selected = null;
          problem = 'Une étape est illisible. Actualisez le tracé.';
        });
      }
    } finally {
      if (mounted && token == run) {
        setState(() {
          task = null;
          if (cancelled) problem = 'Lecture interrompue.';
        });
      }
    }
  }

  Future<void> _remove() async {
    final pack = widget.pack, token = run;
    final ok = await showGlassConfirmationDialog(
      context: context,
      title: 'Retirer les routes de calcul ?',
      message: 'Sans ces routes, le téléphone ne pourra plus calculer de détour hors connexion pour cette copie. La carte, le tracé et le journal GPS seront conservés.',
      confirmLabel: 'Retirer les routes',
      destructiveConfirm: true,
    );
    if (ok != true ||
        !mounted ||
        widget.library.closed ||
        run != token ||
        widget.library.copyOf(pack.id, pack.day) != pack) {
      return;
    }
    setState(() {
      removing = true;
      task = 'Retrait des routes';
      problem = null;
    });
    try {
      await RescueNetwork.remove(pack);
      if (!mounted || run != token) return;
      setState(() {
        info = null;
        report = null;
        selected = null;
      });
    } on FileSystemException {
      if (mounted && run == token) {
        setState(
          () => problem =
              'Retrait impossible. Vérifiez le stockage puis réessayez.',
        );
      }
    } finally {
      if (mounted && run == token) {
        setState(() {
          task = null;
          removing = false;
        });
      }
    }
    if (mounted && run == token && problem == null) await _load();
  }

  Future<void> _work({required bool download}) async {
    if (task != null || area == null) return;
    final previous = info, before = run;
    if (download && previous != null && width < previous.width) {
      final ok = await showGlassConfirmationDialog(
        context: context,
        title: 'Réduire la zone de secours ?',
        message:
            'La nouvelle copie couvrira ${widths[width]} de chaque côté du tracé au lieu de ${widths[previous.width]}. Les routes plus éloignées pourront manquer hors connexion.',
        confirmLabel: 'Réduire la zone',
        destructiveConfirm: true,
      );
      if (ok != true || !mounted || widget.library.closed || before != run) {
        return;
      }
    }
    final token = ++run;
    cancelled = false;
    final pack = widget.pack, lib = widget.library;
    bool current() =>
        active(token) &&
        lib.copyOf(pack.id, pack.day) == pack &&
        lib.downloading != pack.id;
    setState(() {
      task = download ? 'Préparation de la zone' : 'Vérification en cours';
      problem = null;
      report = null;
      selected = null;
    });
    try {
      if (download) {
        final copy = await RescueNetwork.download(
          pack,
          area!,
          width,
          lib.api,
          free: rescueFreeBytes,
          current: current,
          progress: (n, total) {
            if (current()) {
              setState(
                () => task = n == total
                    ? 'Contrôle des routes'
                    : 'Téléchargement · $n sur $total',
              );
            }
          },
        );
        if (!current()) return;
        setState(() {
          info = copy;
          task = 'Vérification des écarts';
        });
      }
      final result = await compute(testCoverage, (
        area!,
        pack.dir.path,
        (pack.map['files'] as Map).keys.cast<String>().toSet(),
      ));
      if (current()) setState(() => report = result);
    } on FileSystemException {
      if (current()) {
        setState(
          () => problem = 'Espace insuffisant ou stockage inaccessible. Réduisez la zone. La copie précédente est conservée.',
        );
      }
    } on FormatException catch (e) {
      if (current()) setState(() => problem = e.message);
    } catch (_) {
      if (current()) {
        setState(
          () => problem = 'Données routières indisponibles. Vérifiez le réseau et le service du club. La copie précédente est conservée.',
        );
      }
    } finally {
      final space = await rescueFreeBytes();
      if (mounted && run == token) {
        setState(() {
          task = null;
          free = space;
          if (cancelled) {
            problem = 'Contrôle interrompu. Relancez la vérification.';
          }
        });
      }
    }
  }

  static String _size(int n) => n < 1000000
      ? '${(n / 1000).ceil()} ko'
      : '${(n / 1000000).toStringAsFixed(1).replaceFirst('.', ',')} Mo';
  static String _date(DateTime d) => DateFormat('dd/MM/yyyy · HH:mm').format(d);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final detail = theme.textTheme.bodySmall?.copyWith(
      color: c.onPrimaryContainer,
    );
    final compact =
        MediaQuery.sizeOf(context).width < 340 ||
        MediaQuery.textScalerOf(context).scale(14) > 19;
    final copy = info, res = report, data = area;
    final pack = widget.pack;
    final old =
        copy != null && DateTime.now().difference(copy.saved).inDays > 30;
    final estimate = RescueNetwork.estimate(sectors);
    String count(int n, String one, String many) => '$n ${n > 1 ? many : one}';
    final lowSpace = free != null && free! < estimate + RescueNetwork.reserve;
    final tooLarge = sectors > 160 || lowSpace;
    Widget row(IconData icon, String name, String value, {bool warn = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            spacing: 12,
            children: [
              if (warn)
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: c.error.withValues(alpha: .1),
                  ),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: c.error,
                    size: 20,
                  ),
                )
              else
                RideIconTile(icon),
              Expanded(
                child: Column(
                  spacing: 3,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: theme.textTheme.titleSmall),
                    Text(value, style: detail),
                  ],
                ),
              ),
            ],
          ),
        );
    return EventPanel(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        leading: compact ? null : const RideIconTile(Icons.radar_rounded),
        title: const Text(
          'Couverture hors connexion',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          copy == null
              ? 'Zone de secours à télécharger'
              : 'Zone de secours · version ${copy.version} · ${_size(copy.bytes)}',
        ),
        onExpansionChanged: (visible) {
          open = visible;
          if (visible && task == null) _read();
        },
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (data != null) ...[
            RescuePreview(
              key: _preview,
              lines: [for (final ref in data.references) ref.route.path],
              selected: selected?.point,
            ),
            if (selected != null)
              TextButton.icon(
                onPressed: () => setState(() => selected = null),
                icon: const Icon(Icons.zoom_out_map),
                label: const Text('Voir tout le parcours'),
              ),
            const SizedBox(height: 8),
            row(
              Icons.route,
              'Tracé',
              '${count(data.references.length, 'tronçon', 'tronçons')} · ${_date(pack.saved)}${data.incomplete.isEmpty ? '' : '\nManquant · ${data.incomplete.join(', ')}'}',
              warn: data.incomplete.isNotEmpty,
            ),
            row(
              Icons.map_outlined,
              'Fond de carte',
              '${res == null
                  ? pack.map['vector'] >= 10
                        ? 'Détails enregistrés'
                        : 'Copie partielle'
                  : count(res.mapGaps, 'zone manquante', 'zones manquantes')} · ${_date(pack.saved)}',
              warn: (res?.mapGaps ?? 0) > 0 || pack.map['vector'] < 10,
            ),
            row(
              Icons.alt_route_rounded,
              'Recalcul',
              [
                if (copy == null)
                  'Aucune route téléchargée'
                else
                  _date(copy.saved),
                if (old) 'Données de plus de 30 jours',
                if (res != null && copy != null)
                  '${count(res.gaps, 'zone', 'zones')} sans route · ${res.linked}/${res.samples} écarts vérifiés',
              ].join('\n'),
              warn: old || copy == null || (res?.gaps ?? 0) > 0,
            ),
            if (res != null && res.issues.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Voir les zones'),
                children: [
                  for (final issue in res.issues)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      selected: selected == issue,
                      selectedColor: c.secondary,
                      selectedTileColor: c.secondary.withValues(alpha: .09),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      title: Text(issue.label),
                      trailing: const Icon(Icons.my_location),
                      onTap: () {
                        setState(() => selected = issue);
                        final preview = _preview.currentContext;
                        if (preview != null) {
                          Scrollable.ensureVisible(preview, alignment: .1);
                        }
                      },
                    ),
                ],
              ),
            Divider(height: 28, color: c.onPrimary.withValues(alpha: .12)),
            const EventSectionTitle('Zone de secours'),
            const SizedBox(height: 8),
            Text(
              'Largeur autour du tracé et des variantes publiées',
              style: detail,
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: compact ? 8 : 0,
              children: [
                for (final entry in widths.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: width == entry.key,
                    onSelected: task != null
                        ? null
                        : (_) {
                            setState(() {
                              width = entry.key;
                              sectors = data.cells(width).length;
                            });
                          },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Volume estimé · ${_size(estimate)}\nEspace libre · ${free == null ? 'non mesuré' : _size(free!)}',
              style: theme.textTheme.bodyMedium,
            ),
            if (tooLarge) ...[
              const SizedBox(height: 8),
              Text(
                sectors > 160
                    ? 'Zone trop étendue. Réduisez la largeur ou choisissez une journée.'
                    : 'Espace insuffisant. Réduisez la largeur ou libérez du stockage.',
                style: TextStyle(color: c.error),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Le serveur reçoit uniquement les carrés de carte à télécharger. Les données OpenStreetMap peuvent être incomplètes. Vérifiez les panneaux sur place.',
              style: detail,
            ),
            if (task == null && data.references.isNotEmpty) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: tooLarge ? null : () => _work(download: true),
                icon: const Icon(Icons.download),
                label: Text(
                  copy == null
                      ? 'Télécharger la zone'
                      : width > copy.width
                      ? 'Étendre la zone'
                      : width < copy.width
                      ? 'Réduire la zone'
                      : (res?.gaps ?? 0) > 0
                      ? 'Compléter le téléchargement'
                      : 'Actualiser la zone',
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _work(download: false),
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text(
                  'Tester la couverture',
                  textAlign: TextAlign.center,
                ),
              ),
              if (copy != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: c.error),
                  onPressed: _remove,
                  child: const Text(
                    'Retirer les routes de calcul',
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ],
          if (task != null) ...[
            const LinearProgressIndicator(),
            Semantics(liveRegion: true, child: Text(task!)),
            if (!removing)
              TextButton(
                onPressed: () => setState(() => cancelled = true),
                child: const Text('Interrompre'),
              ),
          ],
          if (problem != null)
            Semantics(
              liveRegion: true,
              child: Text(problem!, style: TextStyle(color: c.error)),
            ),
        ],
      ),
    );
  }
}
