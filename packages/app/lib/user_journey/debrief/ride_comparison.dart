import 'dart:math' as math;

import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'ride_summary.dart';

class RideComparison extends StatefulWidget {
  final RideSummary subject;
  final List<RideSummary> peers;
  final VoidCallback? refresh;
  const RideComparison({
    super.key,
    required this.subject,
    required this.peers,
    required this.refresh,
  });

  @override
  State<RideComparison> createState() => _RideComparisonState();
}

class _RideComparisonState extends State<RideComparison>
    with AutomaticKeepAliveClientMixin {
  late RideSummary? selected = widget.peers.length == 1
      ? widget.peers.single
      : widget.peers.where((r) => r.mine).firstOrNull;
  static const group = 'Médiane du groupe';

  @override
  bool get wantKeepAlive => true;

  Future<void> _pick() async {
    final peers = widget.peers;
    final searchable = peers.length > 6;
    late final names = [
      for (final rider in peers) foldSearch('${rider.label} ${rider.name}'),
    ];
    var search = '';
    final choice = await showRideSheet<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final terms = search.split(' ');
          final rows = search.isEmpty
              ? peers
              : [
                  for (final (i, name) in names.indexed)
                    if (terms.every(name.contains)) peers[i],
                ];
          return CustomScrollView(
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              const SliverToBoxAdapter(
                child: RideSheetHeader(
                  title: 'Comparer avec',
                  icon: Icons.compare_arrows_rounded,
                ),
              ),
              if (searchable)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: RideSheetSearch(
                      hint: 'Chercher un participant',
                      onChanged: (text) =>
                          update(() => search = foldSearch(text)),
                    ),
                  ),
                ),
              if (search.isEmpty)
                SliverToBoxAdapter(
                  child: RideSheetOption(
                    icon: Icons.groups_rounded,
                    title: group,
                    subtitle: '${peers.length} autres trajets',
                    selected: selected == null,
                    onTap: () => Navigator.pop(context, 0),
                  ),
                ),
              if (rows.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Aucun participant trouvé.'),
                  ),
                ),
              SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final rider = rows[i];
                  final stats = [
                    if (rider.distance != null) rideDistance(rider.distance!),
                    if (rider.seconds != null) rideTime(rider.seconds!),
                  ];
                  return RideSheetOption(
                    icon: Icons.two_wheeler_rounded,
                    title: rider.label,
                    subtitle: stats.isEmpty ? null : stats.join(' · '),
                    selected: rider == selected,
                    onTap: () => Navigator.pop(context, rider.id),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || choice == null) return;
    setState(
      () => selected = widget.peers.where((r) => r.id == choice).firstOrNull,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context), c = theme.colorScheme;
    final reference = selected;
    final peers = reference == null ? widget.peers : [reference];
    final other = HollyTheme.scheduled(theme.brightness);
    final metrics = <Widget>[];
    for (final m in RideMetric.values) {
      final current = m.read(widget.subject);
      final result = m.median(peers);
      if (current == null || result == null) continue;
      metrics.add(
        _Pair(
          key: ValueKey(m),
          metric: m,
          a: m.displayValue(current),
          b: m.displayValue(result.value),
          labelA: widget.subject.label,
          labelB: reference?.label ?? group,
          sample: result.count < peers.length
              ? '${result.count}/${peers.length}'
              : null,
        ),
      );
    }
    Widget label(String text, Color color, TextAlign alignment) => Expanded(
      child: Tooltip(
        message: text,
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignment,
          style: theme.textTheme.labelLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Material(
              color: other.withValues(alpha: .08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: other.withValues(alpha: .26)),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 5,
                ),
                onTap: widget.peers.length > 1 ? _pick : null,
                title: Text('Comparer avec', style: theme.textTheme.bodySmall),
                subtitle: Text(
                  reference?.label ?? group,
                  style: theme.textTheme.titleMedium?.copyWith(color: other),
                ),
                trailing: widget.peers.length > 1
                    ? Icon(Icons.expand_more_rounded, color: other)
                    : null,
              ),
            ),
          ),
        ),
        PinnedHeaderSliver(
          child: Container(
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                c.onPrimary.withValues(alpha: .04),
                c.primaryContainer,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Row(
              spacing: 6,
              children: [
                label(widget.subject.label, c.secondary, TextAlign.start),
                Expanded(
                  child: Tooltip(
                    message:
                        'Différence entre le trajet à gauche et celui à droite',
                    child: Text(
                      'Écart',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
                label(
                  reference?.label ??
                      (MediaQuery.textScalerOf(context).scale(14) > 18
                          ? 'Groupe'
                          : 'Groupe · ${peers.length}'),
                  other,
                  TextAlign.end,
                ),
              ],
            ),
          ),
        ),
        SliverList.list(
          children: [
            if (metrics.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('Aucune mesure commune à ces trajets.'),
              ),
            ...metrics,
            TextButton.icon(
              onPressed: widget.refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Actualiser'),
            ),
            const SizedBox(height: 8),
            Text(
              reference == null
                  ? 'Médiane des autres participants sur la même étape. Chaque mesure utilise uniquement les trajets qui la renseignent. Une fraction indique combien ont pu être comparés.'
                  : 'Trajets de la même étape. Seules les mesures disponibles pour les deux trajets apparaissent.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
          ],
        ),
      ],
    );
  }
}

class _Pair extends StatelessWidget {
  final RideMetric metric;
  final num a, b;
  final String labelA, labelB;
  final String? sample;
  const _Pair({
    super.key,
    required this.metric,
    required this.a,
    required this.b,
    required this.labelA,
    required this.labelB,
    this.sample,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final other = HollyTheme.scheduled(theme.brightness);
    final ceiling = math.max(a, b);
    final showBars = ceiling > 0 && math.min(a, b) >= 0;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final first = metric.format(a), second = metric.format(b);
    final gap = first == second
        ? '='
        : '${a > b ? "+" : "−"}${metric.format((a - b).abs())}';
    Widget bar(num v, Color color, bool alignRight) => Expanded(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: v / ceiling),
        duration: reduced ? Duration.zero : const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (_, p, _) => Directionality(
          textDirection: alignRight ? TextDirection.rtl : TextDirection.ltr,
          child: LinearProgressIndicator(
            borderRadius: BorderRadius.circular(4),
            minHeight: 5,
            value: p,
            color: color,
            backgroundColor: color.withValues(alpha: .12),
          ),
        ),
      ),
    );
    final title = metric.title + (sample == null ? '' : ' · $sample');
    return Semantics(
      excludeSemantics: true,
      label: '$title. $labelA, $first. $labelB, $second. Écart, $gap.',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: Text(
                    first,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: c.secondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: c.onPrimary.withValues(alpha: .06),
                      ),
                      child: Text(
                        gap,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    second,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: other,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (showBars)
              Row(
                spacing: 12,
                children: [bar(a, c.secondary, false), bar(b, other, true)],
              ),
          ],
        ),
      ),
    );
  }
}
