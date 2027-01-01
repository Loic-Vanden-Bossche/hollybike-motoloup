import 'dart:convert';

import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/solo/solo_trace.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/weather/widgets/radar_screen.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'detour.dart';
import 'passage.dart';
import 'prepare_group_plan.dart';
import 'road_check.dart';

String _date(int seconds, [String format = 'dd/MM/yyyy · HH:mm']) => DateFormat(
  format,
  'fr_FR',
).format(DateTime.fromMillisecondsSinceEpoch(seconds * 1000));
String _km(num meters) =>
    '${NumberFormat('0.#', 'fr_FR').format(meters / 1000)} km';
String _signed(num n) => n > 0
    ? '+'
    : n < 0
    ? '−'
    : '';

class RoadCheckPage extends StatefulWidget {
  final EventDetails? event;
  final BoardRequest? board;
  final CrewWatch? Function(int? step)? variantCrew;
  final Future<RoadReport> Function() load;
  final Future<Detour> Function(RoadReport, RoadAlert) detour;
  const RoadCheckPage({
    super.key,
    this.event,
    this.board,
    this.variantCrew,
    required this.load,
    required this.detour,
  });
  @override
  State<RoadCheckPage> createState() => _RoadCheckPageState();
}

class _RoadCheckPageState extends State<RoadCheckPage> {
  late Future<RoadReport> _future = widget.load();
  RoadAlert? _busy;
  String? _error;
  RoadAlert? _failed;
  RoadAlert? _selected;

  void _open(RoadReport report, RoadAlert alert) {
    setState(() => _selected = alert);
    openPassage(context, roadPassage(report, alert));
  }

  void _refresh() => setState(() {
    _failed = null;
    _future = widget.load();
  });

  Future<void> _calculate(RoadReport report, RoadAlert alert) async {
    if (_busy != null) return;
    setState(() {
      _busy = alert;
      _failed = null;
    });
    try {
      final result = await widget.detour(report, alert);
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      // RouteWeather orders the original stages by position. The detour
      // report itself contains a single stage and loses that index.
      final steps = [...?widget.event?.journeySteps]
        ..sort((a, b) => a.position.compareTo(b.position));
      final step = steps.isEmpty
          ? widget.event?.currentStepId
          : steps[alert.stage].id;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _VariantPage(
            result,
            widget.event?.event.id,
            step,
            widget.variantCrew,
            widget.board,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _failed = alert;
      _error = e is FormatException
          ? e.message
          : 'Calcul indisponible. Réessayez avec une connexion.';
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<RoadReport>(
    future: _future,
    builder: (context, state) {
      final ready = state.connectionState == ConnectionState.done;
      final report = state.data;
      // Preserve the passage through a refresh, even if its ETA changes.
      final previous = _selected;
      final selected =
          report?.alerts
              .where(
                (a) =>
                    previous != null &&
                    a.stage == previous.stage &&
                    a.at == previous.at &&
                    a.title == previous.title,
              )
              .firstOrNull ??
          report?.alerts.firstOrNull;
      return Scaffold(
        appBar: AppBar(
          title: const FittedBox(child: Text('État du parcours')),
          actions: [
            if (report != null)
              IconButton(
                tooltip: 'Radar des précipitations',
                onPressed: !ready || _busy != null
                    ? null
                    : selected != null
                    ? () => openPassageRadar(
                        context,
                        roadPassage(report, selected),
                      )
                    : () => openRadar(
                        context,
                        title: report.plan['title'],
                        lines: [
                          for (final stage in report.stages)
                            [for (final p in stage.path) p.coordinates],
                        ],
                      ),
                icon: const Icon(Icons.radar_rounded),
              ),
            IconButton(
              tooltip: 'Actualiser',
              onPressed: !ready || _busy != null ? null : _refresh,
              icon: !ready && report != null
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 280),
            child: !ready && report == null
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 16,
                      children: [
                        CircularProgressIndicator(),
                        Text('Vérification du tracé…'),
                      ],
                    ),
                  )
                : report == null
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        spacing: 16,
                        children: [
                          const Icon(Icons.route_outlined, size: 36),
                          const Text(
                            'Impossible de lire le tracé de la sortie. Vérifiez la connexion et les étapes.',
                            textAlign: TextAlign.center,
                          ),
                          FilledButton(
                            onPressed: _refresh,
                            child: const Text('Réessayer'),
                          ),
                        ],
                      ),
                    ),
                  )
                : IgnorePointer(
                    ignoring: !ready,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                      children: [
                        _Overview(
                          report,
                          selected: selected,
                          onOpen: (a) => _open(report, a),
                        ),
                        for (final alert in report.alerts)
                          _AlertCard(
                            alert,
                            report,
                            onOpen: () => _open(report, alert),
                            selected: selected == alert,
                            busy: _busy == alert,
                            error: _failed == alert ? _error : null,
                            onDetour:
                                _busy == null && alert.notice?.canDetour == true
                                ? () => _calculate(report, alert)
                                : null,
                          ),
                        _Sources(report),
                      ],
                    ),
                  ),
          ),
        ),
      );
    },
  );
}

class _Overview extends StatelessWidget {
  final RoadReport report;
  final RoadAlert? selected;
  final ValueChanged<RoadAlert> onOpen;
  const _Overview(this.report, {required this.selected, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final n = report.alerts.length;
    final total = report.plan['distance'] as num;
    final closure = report.alerts.any((a) => a.blocking);
    final accent = closure
        ? c.error
        : n > 0 || report.partial
        ? c.copper
        : c.secondary;
    final title = n == 0
        ? (report.partial
              ? 'Vérification incomplète'
              : 'Aucune alerte détectée')
        : n == 1
        ? '1 point à vérifier'
        : '$n points à vérifier';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              c.secondary.withValues(alpha: .14),
              c.primaryContainer,
            ),
            c.primaryContainer,
          ],
        ),
        border: Border.all(color: c.secondary.withValues(alpha: .23)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(report.plan['title'], style: theme.textTheme.titleMedium),
          Text(
            '${_date(report.plan['start'], 'd MMM · HH:mm')}   /   ${_km(total)}',
            style: TextStyle(color: c.onPrimaryContainer),
          ),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: accent,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (selected case final alert?) ...[
            _Timeline(report, alert, onOpen),
            Material(
              borderRadius: BorderRadius.circular(16),
              color: c.secondary.withValues(alpha: .1),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onOpen(alert),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    spacing: 10,
                    children: [
                      Icon(Icons.pin_drop_outlined, color: c.secondary),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              'Voir au ${passageKm(report.stages[alert.stage].offset + alert.at)}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: c.secondary,
                              ),
                            ),
                            Text(
                              '${alert.title} · ${_date(alert.passage, 'HH:mm')}',
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: c.secondary),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (report.published == null)
            Text(
              'Trafic indisponible ou ancien. Fermetures non vérifiées.',
              style: TextStyle(color: c.copper),
            )
          else if (report.alerts.every((a) => a.weather))
            Text(
              'Aucun incident signalé · Bison Futé',
              style: theme.textTheme.bodySmall,
            ),
          if (report.forecasts != report.samples)
            Text(
              report.forecasts == 0
                  ? 'Météo indisponible pour ces horaires.'
                  : 'Météo partielle sur ${report.forecasts} des ${report.samples} points.',
              style: TextStyle(color: c.copper),
            ),
          Text(
            'Trafic partiel en France · Horaires estimés',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline(this.report, this.selected, this.onOpen);
  final RoadReport report;
  final RoadAlert selected;
  final ValueChanged<RoadAlert> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final total = report.plan['distance'] as num;
    double meters(RoadAlert a) => report.stages[a.stage].offset + a.at;
    return SizedBox(
      height: 48,
      child: LayoutBuilder(
        builder: (_, box) {
          final width = (box.maxWidth - 48).clamp(0.0, double.infinity);
          double x(RoadAlert a) => width * (meters(a) / total).clamp(0.0, 1.0);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (details) {
              // Overlapping hit boxes should never steal another marker’s tap.
              final tap = details.localPosition.dx - 24;
              double distance(RoadAlert a) => (tap - x(a)).abs();
              final nearest = report.alerts.reduce(
                (a, b) => distance(a) <= distance(b) ? a : b,
              );
              onOpen(nearest);
            },
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  curve: Curves.easeOutCubic,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 450),
                  builder: (_, t, _) => LinearProgressIndicator(
                    value: t,
                    minHeight: 3,
                    color: c.secondary,
                    backgroundColor: c.secondary.withValues(alpha: .12),
                  ),
                ),
                for (final a in [
                  ...report.alerts.where((a) => a != selected),
                  selected,
                ])
                  Positioned(
                    left: x(a),
                    child: Semantics(
                      container: true,
                      selected: a == selected,
                      button: true,
                      label: '${a.title} · Voir au ${passageKm(meters(a))}',
                      onTap: () => onOpen(a),
                      child: SizedBox.square(
                        dimension: 48,
                        child: Icon(
                          a == selected
                              ? (a.weather
                                    ? Icons.cloud_circle_rounded
                                    : Icons.warning_rounded)
                              : Icons.circle,
                          size: a == selected ? 28 : 16,
                          color: a.blocking ? c.error : c.copper,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  final RoadAlert alert;
  final RoadReport report;
  final bool busy, selected;
  final VoidCallback onOpen;
  final String? error;
  final VoidCallback? onDetour;
  const _AlertCard(
    this.alert,
    this.report, {
    required this.onOpen,
    required this.selected,
    this.busy = false,
    this.error,
    this.onDetour,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final a = alert;
    final notice = a.notice;
    final color = a.blocking ? c.error : c.copper;
    final label = [
      if (report.stages.length > 1) 'Étape ${a.stage + 1}',
      'Prévu à ${passageTime(a.passage)}',
    ].join('  ·  ');
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected
              ? c.secondary
              : color.withValues(alpha: a.blocking ? .45 : .2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          Row(
            spacing: 10,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: color.withValues(alpha: .13),
                child: Icon(
                  a.blocking
                      ? Icons.block_rounded
                      : a.weather
                      ? Icons.thunderstorm_outlined
                      : notice?.kind == 'works'
                      ? Icons.construction_rounded
                      : Icons.warning_amber_rounded,
                  size: 20,
                  color: color,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(a.title, style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
            ],
          ),
          if (a.place.isNotEmpty)
            Text(a.place, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (a.details.isNotEmpty) Text(a.details),
          if (notice?.end != null)
            Text(
              'Fin annoncée le ${_date(notice!.end!)}',
              style: theme.textTheme.bodySmall,
            ),
          Text(
            a.weather
                ? 'Open-Meteo · Prévision de ${_date(a.date - 3600, 'HH:mm')} à ${_date(a.date, 'HH:mm')}'
                : 'Bison Futé · Mis à jour le ${_date(a.date)}',
            style: TextStyle(fontSize: 13, color: c.onPrimaryContainer),
          ),
          TextButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.map_outlined),
            label: Text(
              'Voir au ${passageKm(report.stages[a.stage].offset + a.at)}',
            ),
          ),
          if (error != null) Text(error!, style: TextStyle(color: c.error)),
          if (busy)
            const LinearProgressIndicator()
          else if (onDetour != null)
            OutlinedButton.icon(
              onPressed: onDetour,
              icon: const Icon(Icons.alt_route_rounded),
              label: const Text(
                'Chercher une variante',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}

class _VariantPage extends StatefulWidget {
  final Detour result;
  final int? eventId, stepId;
  final CrewWatch? Function(int? step)? variantCrew;
  final BoardRequest? board;
  const _VariantPage(
    this.result,
    this.eventId,
    this.stepId,
    this.variantCrew,
    this.board,
  );

  @override
  State<_VariantPage> createState() => _VariantPageState();
}

class _VariantPageState extends State<_VariantPage> {
  late final result = widget.result;
  late final eventId = widget.eventId;
  late final stepId = widget.stepId;
  late RoadAlert? _selected = result.report.alerts.firstOrNull;

  void _open(RoadAlert alert) {
    setState(() => _selected = alert);
    openPassage(context, roadPassage(result.report, alert));
  }

  @override
  Widget build(BuildContext context) {
    final report = result.report;
    final c = Theme.of(context).colorScheme;
    final minutes = (result.extraSeconds / 60).round();
    final points = [for (final p in report.stages.single.path) p.coordinates];
    return Scaffold(
      appBar: AppBar(title: const FittedBox(child: Text('Variante proposée'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            SoloTrace(
              path: result.original,
              dashedPlan: c.isClub,
              recorded: points,
              title: report.plan['title'],
            ),
            const SizedBox(height: 12),
            Text(
              c.isClub
                  ? 'Trait continu · variante. Pointillés · trajet initial.'
                  : 'Variante en turquoise · Original en gris',
              style: TextStyle(color: c.onPrimaryContainer),
            ),
            const SizedBox(height: 8),
            Text(
              '${_signed(result.extraMeters)}${_km(result.extraMeters.abs())}   ·   ${_signed(minutes)}${minutes.abs()} min',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              'IGN · Calcul du ${_date(result.calculated)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            _Overview(report, selected: _selected, onOpen: _open),
            for (final alert in report.alerts)
              _AlertCard(
                alert,
                report,
                selected: _selected == alert,
                onOpen: () => _open(alert),
              ),
            const SizedBox(height: 16),
            const Text(
              'Le guidage couvre cette étape uniquement. Le parcours du groupe et les étapes suivantes restent inchangés. Vérifiez la signalisation sur place.',
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                if (!fresh(
                  report.published!,
                  DateTime.now().millisecondsSinceEpoch ~/ 1000,
                )) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Actualisez les conditions avant de repartir.',
                      ),
                    ),
                  );
                  return;
                }
                openGuidance(
                  context,
                  title: report.plan['title'],
                  eventId: eventId,
                  stepId: stepId,
                  variant: true,
                  crew: widget.variantCrew?.call(stepId),
                  track: Future.value(jsonEncode(report.stages.single.track)),
                );
              },
              icon: const Icon(Icons.navigation_outlined),
              label: const Text(
                'Guider sur la variante',
                textAlign: TextAlign.center,
              ),
            ),
            if (widget.board != null && stepId != null) ...[
              const SizedBox(height: 12),
              PrepareGroupPlan(
                step: stepId!,
                result: result,
                request: widget.board!,
              ),
            ],
            _Sources(report),
          ],
        ),
      ),
    );
  }
}

class _Sources extends StatelessWidget {
  final RoadReport report;
  const _Sources(this.report);

  Future<void> _open(BuildContext context, String url) async {
    try {
      if (await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {}
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Impossible d’ouvrir la source.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (report.published != null)
          Text(
            'Bison Futé · ${_date(report.published!)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        Text(
          'Open-Meteo · ${report.forecasts}/${report.samples} points de passage couverts',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Text(
          'Couverture partielle du réseau français. Les avis à proximité peuvent concerner une autre voie ou un seul sens.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Text(
          'Les horaires sont estimés. Vérifiez les arrêtés locaux et la signalisation avant de partir. Les conditions peuvent évoluer.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: () => _open(
                context,
                'https://www.bison-fute.gouv.fr/maintenant.html',
              ),
              child: const Text('Bison Futé ↗'),
            ),
            TextButton(
              onPressed: () => _open(context, 'https://open-meteo.com/'),
              child: const Text('Open-Meteo ↗'),
            ),
          ],
        ),
      ],
    ),
  );
}
