import 'package:hollybike/shared/utils/strings.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../debrief/ride_summary.dart';

/// Personal and club rides share one layout. Their data sources, permissions
/// and available actions stay with the screen that owns each ride.
class RideHistoryTile extends StatelessWidget {
  final DateTime date;
  final bool chronological;
  final String title;
  final String? subtitle;
  final int? meters, seconds;
  final bool durationFirst;
  final Widget? preview, action;
  final List<Widget> details;
  final String actionLabel;
  final String? actionTooltip;
  final VoidCallback onTap;

  const RideHistoryTile({
    super.key,
    required this.date,
    required this.title,
    required this.meters,
    required this.seconds,
    required this.details,
    required this.actionLabel,
    this.actionTooltip,
    required this.onTap,
    this.chronological = true,
    this.subtitle,
    this.durationFirst = false,
    this.preview,
    this.action,
  });

  static final _shortDay = DateFormat('EEE d', 'fr_FR');
  static final _day = DateFormat('d MMM yyyy', 'fr_FR');
  static final _fullDay = DateFormat('d MMMM yyyy', 'fr_FR');
  static final _time = DateFormat("HH'h'mm", 'fr_FR');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final day = (chronological ? _shortDay : _day).format(date);
    final time = _time.format(date);
    final scale = MediaQuery.textScalerOf(context);
    return Material(
      color: c.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: c.outlineVariant.withValues(alpha: .36)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, box) {
                  final compact = box.maxWidth < scale.scale(265);
                  final labels = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        label: '${_fullDay.format(date)} à $time',
                        excludeSemantics: true,
                        child: Text(
                          '${capitalize(day)}  ·  $time',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: c.secondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        maxLines: compact ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 17,
                          height: 1.17,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.onPrimaryContainer,
                            height: 1.28,
                          ),
                        ),
                      ],
                    ],
                  );
                  final facts = _RideFigures(meters, seconds, durationFirst);
                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        labels,
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: facts),
                            if (preview != null) ...[
                              const SizedBox(width: 8),
                              SizedBox.square(dimension: 74, child: preview),
                            ],
                          ],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [labels, const SizedBox(height: 10), facts],
                        ),
                      ),
                      if (preview != null) ...[
                        const SizedBox(width: 10),
                        SizedBox.square(
                          dimension: (box.maxWidth * .31).clamp(86.0, 112.0),
                          child: preview,
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Divider(
                height: 1,
                color: c.outlineVariant.withValues(alpha: .32),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 32),
                  child: Wrap(
                    runAlignment: WrapAlignment.center,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Wrap(spacing: 14, runSpacing: 4, children: details),
                      action ??
                          Tooltip(
                            message: actionTooltip ?? actionLabel,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    actionLabel,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: c.secondary,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: c.secondary,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RideFigures extends StatelessWidget {
  final int? distance, time;
  final bool durationFirst;
  const _RideFigures(this.distance, this.time, this.durationFirst);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final distance = this.distance, time = this.time;
    final measures = <(String, IconData)>[
      if (distance != null && distance >= 0)
        (rideDistance(distance), Icons.route_rounded),
      if (time != null && time >= 0) (rideTime(time), Icons.schedule_rounded),
    ];
    if (measures.isEmpty) {
      return Text('Mesures indisponibles', style: theme.textTheme.bodySmall);
    }
    if (durationFirst && measures.length == 2) {
      measures.insert(0, measures.removeLast());
    }
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          measures.first.$1,
          style: theme.textTheme.titleLarge?.copyWith(
            fontSize: 22,
            height: 1.15,
          ),
        ),
        if (measures.length == 2)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Icon(measures.last.$2, color: c.secondary, size: 16),
              Flexible(
                child: Text(
                  measures.last.$1,
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 13),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class RideStat extends StatelessWidget {
  final IconData icon;
  final String text;
  final String tooltip;
  final bool accent;

  const RideStat({
    super.key,
    required this.icon,
    required this.text,
    required this.tooltip,
    this.accent = false,
  });

  factory RideStat.ascent(num meters, {bool accent = false}) {
    final value = '${rideNumber(meters, decimals: 0)} m';
    return RideStat(
      icon: Icons.trending_up_rounded,
      text: 'D+ $value',
      tooltip: 'Dénivelé positif · $value',
      accent: accent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(icon, size: 17, color: c.secondary),
          Flexible(
            child: Text(
              text,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: accent ? c.secondary : c.onPrimaryContainer,
                fontWeight: accent ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
