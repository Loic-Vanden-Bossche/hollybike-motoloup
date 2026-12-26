import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/profile/widgets/journey_outlines.dart';
import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../debrief/ride_summary.dart';
import '../type/journey_order.dart';
import '../type/user_journey.dart';
import 'journey_thumbnail.dart';
import 'user_journey_modal.dart';

class JourneyHistoryCard extends StatelessWidget {
  final UserJourney journey;
  final MinimalUser user;
  final JourneyOutlines? outlines;
  final JourneyOrder order;
  final ValueChanged<UserJourney>? onSelected;
  final VoidCallback onDeleted;

  const JourneyHistoryCard({
    super.key,
    required this.journey,
    required this.user,
    required this.outlines,
    required this.order,
    required this.onDeleted,
    this.onSelected,
  });

  void _details(BuildContext context) => UserJourneyModal(
    journey: journey,
    user: user,
    isCurrentEvent: false,
    onDeleted: onDeleted,
  ).show(context);

  void _map(BuildContext context, String title) {
    context.router.push(
      UserJourneyMapRoute(
        journeyId: journey.id,
        fileUrl: journey.file,
        eventId: journey.eventId,
        stepId: journey.stepId,
        title: title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final step = journey.stepName?.trim() ?? '';
    final event = journey.eventName?.trim() ?? '';
    final name = journey.name?.trim() ?? '';
    // A linked ride's stored name can be "event x step". Prefer live labels.
    final prefix = '$event x ';
    final title = [
      step,
      if (event.isNotEmpty && name.startsWith(prefix))
        name.substring(prefix.length).trim(),
      event,
      name,
    ].firstWhere((part) => part.isNotEmpty, orElse: () => 'Trajet du club');
    final date = journey.createdAt.toLocal();
    final day = DateFormat(
      order.chronological ? 'EEE d' : 'd MMM yyyy',
      'fr_FR',
    ).format(date);
    final time = DateFormat("HH'h'mm", 'fr_FR').format(date);
    final hasMap = journey.file.trim().isNotEmpty;
    final selected = onSelected;
    final gain = journey.totalElevationGain;
    final summit = journey.maxElevation;
    final scale = MediaQuery.textScalerOf(context);
    return Material(
      color: c.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: c.outlineVariant.withValues(alpha: .36)),
      ),
      child: InkWell(
        onTap: () => _details(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, box) {
                  final compact = box.maxWidth < scale.scale(265);
                  final preview = JourneyThumbnail(
                    outlines: outlines,
                    id: journey.id,
                    title: title,
                    onTap: () => _map(context, title),
                  );
                  final labels = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        label: journey.dateLabel,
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
                      if (event.isNotEmpty && title != event) ...[
                        const SizedBox(height: 3),
                        Text(
                          event,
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
                  final facts = _RideFigures(ride: journey, order: order);
                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        labels,
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: facts),
                            if (hasMap) ...[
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
                      if (hasMap) ...[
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
                      Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          if (gain != null && gain.isFinite && gain >= 0)
                            _Altitude(
                              icon: Icons.trending_up_rounded,
                              label: 'Dénivelé positif',
                              prefix: 'D+',
                              value: gain,
                              accent: order == JourneyOrder.climb,
                            ),
                          if (summit != null && summit.isFinite)
                            _Altitude(
                              icon: Icons.terrain_outlined,
                              label: 'Altitude maximale',
                              prefix: 'Max.',
                              value: summit,
                            ),
                        ],
                      ),
                      if (selected == null)
                        Tooltip(
                          message: 'Bilan moto et comparaison',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Bilan',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: c.secondary,
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: c.secondary,
                                size: 20,
                              ),
                            ],
                          ),
                        )
                      else
                        TextButton.icon(
                          onPressed: !hasMap ? null : () => selected(journey),
                          icon: const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 18,
                          ),
                          label: const Text('Choisir'),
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
  final UserJourney ride;
  final JourneyOrder order;
  const _RideFigures({required this.ride, required this.order});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final distance = ride.totalDistance;
    final time = ride.totalTime;
    final measures = <(String, IconData)>[
      if (distance != null && distance >= 0)
        (rideDistance(distance), Icons.route_rounded),
      if (time != null && time >= 0) (rideTime(time), Icons.schedule_rounded),
    ];
    if (measures.isEmpty) {
      return Text('Mesures indisponibles', style: theme.textTheme.bodySmall);
    }
    if (order == JourneyOrder.duration && measures.length == 2) {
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

class _Altitude extends StatelessWidget {
  final IconData icon;
  final String label;
  final String prefix;
  final double value;
  final bool accent;
  const _Altitude({
    required this.icon,
    required this.label,
    required this.prefix,
    required this.value,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final text = '${rideNumber(value, decimals: 0)} m';
    return Tooltip(
      message: '$label · $text',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(icon, size: 17, color: c.secondary),
          Flexible(
            child: Text(
              '$prefix $text',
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
