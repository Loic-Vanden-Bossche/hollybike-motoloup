import 'package:material_ui/material_ui.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/theme/spacing.dart';

import '../../services/event/event_repository.dart';
import '../../types/event_details.dart';
import '../../types/event_status_state.dart';
import '../../types/event_summary.dart';

class EventSummaryCard extends StatefulWidget {
  final EventDetails details;

  const EventSummaryCard({super.key, required this.details});

  @override
  State<EventSummaryCard> createState() => _EventSummaryCardState();
}

class _EventSummaryCardState extends State<EventSummaryCard> {
  late Future<EventSummary> summary;

  void load() {
    summary = context.read<EventRepository>().eventApi.getSummary(
      widget.details.event.id,
    );
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(EventSummaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.details, oldWidget.details)) load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final finished = widget.details.event.status == EventStatusState.finished;
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              scheme.secondary.withValues(alpha: .09),
              scheme.primaryContainer,
            ),
            scheme.primaryContainer,
          ],
        ),
        border: Border.all(color: scheme.secondary.withValues(alpha: .22)),
      ),
      child: FutureBuilder<EventSummary>(
        future: summary,
        builder: (context, snapshot) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    finished ? 'Bilan de la sortie' : 'Suivi de la sortie',
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Actualiser',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => setState(load),
                ),
              ],
            ),
            if (snapshot.connectionState != ConnectionState.done)
              const LinearProgressIndicator()
            else if (snapshot.hasError)
              Row(
                spacing: RideSpacing.small,
                children: [
                  Icon(Icons.cloud_off_outlined, color: scheme.tertiary),
                  Expanded(
                    child: Text(
                      'Données indisponibles. Vérifiez la connexion puis actualisez.',
                      style: TextStyle(
                        color: scheme.onPrimaryContainer,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              )
            else
              _SummaryContent(data: snapshot.requireData),
          ],
        ),
      ),
    );
  }
}

class _SummaryContent extends StatelessWidget {
  final EventSummary data;
  const _SummaryContent({required this.data});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final accent = scheme.secondary;
    final metrics = [
      (Icons.people_outline, data.registrations, accent),
      (
        Icons.route_outlined,
        data.route,
        HollyTheme.scheduled(scheme.brightness),
      ),
      (
        Icons.photo_library_outlined,
        data.gallery,
        HollyTheme.gallery(scheme.brightness),
      ),
    ];
    final spent = data.spent;
    final budget = data.budget;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 540),
      curve: Curves.easeOutCubic,
      child: _RideStats(data: data),
      builder: (context, value, child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth <
                  MediaQuery.textScalerOf(context).scale(270);
              return Flex(
                direction: compact ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: compact
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  for (final (index, (icon, label, tone)) in metrics.indexed)
                    Flexible(
                      fit: compact ? FlexFit.loose : FlexFit.tight,
                      child: Transform.translate(
                        offset: Offset(0, (1 - value) * (8 + index * 6)),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            vertical: RideSpacing.gap,
                            horizontal: compact ? RideSpacing.gap : 4,
                          ),
                          decoration: BoxDecoration(
                            color: tone.withValues(alpha: .075),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: tone.withValues(alpha: .17),
                            ),
                          ),
                          child: Flex(
                            direction: compact
                                ? Axis.horizontal
                                : Axis.vertical,
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              Icon(icon, size: 22, color: tone),
                              Flexible(
                                child: Text(
                                  label,
                                  textAlign: compact
                                      ? TextAlign.start
                                      : TextAlign.center,
                                  style: TextStyle(
                                    color: scheme.onPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: RideSpacing.gap),
          child!,
          if (spent != null && budget != null && budget > 0) ...[
            const SizedBox(height: RideSpacing.gap),
            LinearProgressIndicator(
              value: value * (spent / budget).clamp(0, 1),
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
              backgroundColor: scheme.onPrimary.withValues(alpha: .12),
              color: spent > budget ? scheme.error : accent,
              semanticsLabel: 'Part du budget dépensée',
            ),
          ],
        ],
      ),
    );
  }
}

class _RideStats extends StatelessWidget {
  const _RideStats({required this.data});
  final EventSummary data;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final balance = data.balance;
    final overBudget = balance != null && balance < 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RideSpacing.gap,
      children: [
        _StatRow(
          Icons.flag_outlined,
          'Trajets terminés',
          '${data.completedRiders}',
          badge: scheme.secondary,
        ),
        if (data.openRecordings > 0)
          _StatRow(
            Icons.sensors_rounded,
            'Enregistrements ouverts',
            '${data.openRecordings}',
            badge: HollyTheme.scheduled(scheme.brightness),
          ),
        if (data.plannedDistance case final distance?)
          _StatRow(Icons.route_outlined, 'Distance prévue', distance),
        if (data.elevationGainMeters case final elevation?)
          _StatRow(
            Icons.landscape_outlined,
            'Dénivelé positif',
            '${elevation.round()} m',
          ),
        if (data.recordedDistance case final distance?)
          _StatRow(Icons.speed_rounded, 'Distance cumulée', distance),
        if (data.recordedDuration case final duration?)
          _StatRow(Icons.timer_outlined, 'Durée cumulée', duration),
        if (data.spent case final spent?) ...[
          Divider(height: 1, color: scheme.onPrimary.withValues(alpha: .12)),
          _StatRow(
            Icons.account_balance_wallet_outlined,
            'Dépenses',
            formatEventMoney(spent),
            valueColor: overBudget ? scheme.error : scheme.onPrimary,
          ),
          if (data.budget case final budget?)
            _StatRow(
              Icons.savings_outlined,
              'Budget',
              formatEventMoney(budget),
            ),
          if (balance != null)
            _StatRow(
              Icons.balance_outlined,
              'Solde',
              formatEventMoney(balance),
              valueColor: overBudget ? scheme.error : scheme.secondary,
            ),
        ],
      ],
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow(
    this.icon,
    this.label,
    this.value, {
    this.badge,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? badge;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onPrimaryContainer;
    final number = Text(
      value,
      style: TextStyle(
        color: badge ?? valueColor ?? scheme.onPrimary,
        fontWeight: FontWeight.w700,
        fontSize: 14,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final title = Text(
      label,
      style: TextStyle(color: muted, fontWeight: FontWeight.w500, fontSize: 13),
    );
    final amount = badge == null
        ? number
        : Container(
            constraints: const BoxConstraints(minWidth: 32),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: badge!.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Center(widthFactor: 1, child: number),
          );
    return MergeSemantics(
      child: Row(
        spacing: RideSpacing.small,
        children: [
          Icon(icon, size: 18, color: badge ?? muted),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stack =
                    constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(205);
                return Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: RideSpacing.small,
                  runSpacing: 4,
                  children: [
                    if (stack)
                      SizedBox(width: double.infinity, child: title)
                    else
                      title,
                    amount,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
