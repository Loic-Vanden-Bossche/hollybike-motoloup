import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/shared/utils/dates.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/event/event_repository.dart';
import '../../types/event_details.dart';
import '../../types/event_status_state.dart';
import '../../types/event_summary.dart';
import 'route_figures.dart';
import 'event_expansion.dart';
import 'event_participations_preview.dart';

/// Shared by the overview and group tabs for one completed event snapshot.
/// The first visible consumer loads it. A refresh replaces the shared future.
class EventSummaryRequest {
  final Future<EventSummary> Function() _load;
  EventSummaryRequest(this._load);

  Future<EventSummary>? _result;
  Future<EventSummary> read({bool refresh = false}) {
    if (refresh) _result = null;
    return _result ??= _load();
  }
}

class EventSummaryCard extends StatefulWidget {
  final EventSummaryRequest? request;
  final EventDetails details;
  final VoidCallback? onParticipants;
  final VoidCallback? onSteps;
  final VoidCallback? onPhotos;
  final VoidCallback? onExpenses;

  const EventSummaryCard({
    super.key,
    required this.details,
    this.request,
    this.onParticipants,
    this.onSteps,
    this.onPhotos,
    this.onExpenses,
  });

  @override
  State<EventSummaryCard> createState() => _EventSummaryCardState();
}

class _EventSummaryCardState extends State<EventSummaryCard> {
  late Future<EventSummary> summary;

  void load({bool refresh = false}) {
    summary =
        widget.request?.read(refresh: refresh) ??
        context.read<EventRepository>().eventApi.getSummary(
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
    if (!identical(widget.details, oldWidget.details) ||
        widget.request != oldWidget.request) {
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final event = widget.details.event;
    final club = ClubScope.customOf(context);
    final finished = event.status == EventStatusState.finished;
    final end = event.endDate ?? event.startDate.add(const Duration(hours: 4));
    return Material(
      color: scheme.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(club?.radius ?? 22),
        side: BorderSide(color: scheme.secondary.withValues(alpha: .23)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: club != null
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.secondary.withValues(alpha: .10),
                    scheme.secondary.withValues(alpha: 0),
                  ],
                ),
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: FutureBuilder<EventSummary>(
          // Discard the previous snapshot when the underlying details change.
          key: ObjectKey(widget.details),
          future: summary,
          builder: (context, snapshot) {
            final loading = snapshot.connectionState != ConnectionState.done;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 3,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              finished
                                  ? 'Bilan de la sortie'
                                  : 'Suivi de la sortie',
                              style: TextStyle(
                                color: scheme.onPrimary,
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (finished && !widget.details.canFinishRecording)
                            Row(
                              spacing: 5,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  color: scheme.secondary,
                                  size: 15,
                                ),
                                Flexible(
                                  child: Text(
                                    'Terminée ${formatPastTime(end)}${widget.details.isParticipating ? ' · Inscrit' : ''}',
                                    style: TextStyle(
                                      color: scheme.secondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actualiser',
                      icon: loading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 21),
                      onPressed: loading
                          ? null
                          : () => setState(() => load(refresh: true)),
                    ),
                  ],
                ),
                ContentReveal(
                  ready: snapshot.hasData || snapshot.hasError,
                  revision: snapshot.data,
                  resize: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (snapshot.hasError) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            spacing: 8,
                            children: [
                              Icon(
                                Icons.cloud_off_outlined,
                                color: scheme.tertiary,
                              ),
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
                          ),
                        ),
                        if (finished && widget.onParticipants != null)
                          TextButton.icon(
                            onPressed: widget.onParticipants,
                            icon: const Icon(Icons.people_outline),
                            label: const Text('Bilan du groupe'),
                          ),
                        if (!finished && widget.onExpenses != null)
                          _expensesButton,
                      ] else if (snapshot.data case final data?)
                        ..._content(context, data),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget get _expensesButton => TextButton.icon(
    onPressed: widget.onExpenses,
    icon: const Icon(Icons.receipt_long_outlined, size: 18),
    label: Text(
      widget.details.expenses == null
          ? 'Mes remboursements'
          : 'Gérer les dépenses',
      textAlign: TextAlign.center,
    ),
  );

  List<Widget> _content(BuildContext context, EventSummary data) {
    final finished = widget.details.event.status == EventStatusState.finished;
    return [
      if (data.plannedDistance != null || data.elevationGainMeters != null)
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: RouteFigures(
            distance: data.plannedDistance,
            gain: data.elevationGainMeters,
            planned: true,
          ),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: _Shortcuts(
          avatars:
              finished &&
                  widget.details.previewParticipants.any(
                    (p) => p.user.profilePicture?.isNotEmpty == true,
                  )
              ? EventParticipantAvatars(
                  participants: widget.details.previewParticipants,
                  faces: 4,
                  size: 21,
                )
              : null,
          items: [
            if (!finished || widget.onParticipants != null)
              (
                Icons.people_alt_outlined,
                finished ? 'Bilan du groupe' : data.registrations,
                widget.onParticipants,
              ),
            if (!finished || widget.onSteps != null)
              (Icons.route_outlined, data.route, widget.onSteps),
            if (!finished ||
                !widget.details.isParticipating && widget.onPhotos != null)
              (Icons.photo_library_outlined, data.gallery, widget.onPhotos),
          ],
        ),
      ),
      if (!finished) ...[
        const Divider(height: 1),
        GroupStatistics(
          key: ObjectKey(data),
          data: data,
          expensesButton: widget.onExpenses == null ? null : _expensesButton,
        ),
      ],
    ];
  }
}

/// During a ride the overview shows live progress. After the ride these
/// totals belong to the group tab, separate from the member's own distance.
class GroupStatistics extends StatefulWidget {
  final EventSummary data;
  final Widget? expensesButton;
  const GroupStatistics({super.key, required this.data, this.expensesButton});

  @override
  State<GroupStatistics> createState() => _GroupStatisticsState();
}

class _GroupStatisticsState extends State<GroupStatistics> {
  bool _groupOpen = false;
  bool _budgetOpen = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final scheme = Theme.of(context).colorScheme;
    final divider = Divider(
      height: 1,
      color: scheme.onPrimary.withValues(alpha: .11),
    );
    final balance = data.balance;
    final hasTotals =
        data.recordedMeters != null || data.recordedSeconds != null;
    final overspent = balance != null && balance < 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.openRecordings > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _StatRow(
              Icons.sensors_rounded,
              'Enregistrements ouverts',
              '${data.openRecordings}',
              badge: ClubScope.customOf(context) == null
                  ? HollyTheme.scheduled(scheme.brightness)
                  : scheme.secondary,
            ),
          ),
        _Disclosure(
          expanded: _groupOpen,
          onToggle: hasTotals
              ? () => setState(() => _groupOpen = !_groupOpen)
              : null,
          title: _StatRow(
            Icons.flag_outlined,
            'Participants avec un trajet',
            data.participants == 0
                ? '0'
                : '${data.completedRiders} sur ${data.participants}',
            badge: scheme.secondary,
          ),
          children: [
            Text(
              'Total du groupe',
              style: TextStyle(
                color: scheme.secondary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (data.recordedDistance case final distance?)
              _StatRow(Icons.speed_rounded, 'Distance cumulée', distance),
            if (data.recordedDuration case final duration?)
              _StatRow(Icons.timer_outlined, 'Durée cumulée', duration),
          ],
        ),
        if (data.spent case final spent?) ...[
          divider,
          _Disclosure(
            expanded: _budgetOpen,
            onToggle: balance == null && widget.expensesButton == null
                ? null
                : () => setState(() => _budgetOpen = !_budgetOpen),
            title: _StatRow(
              Icons.account_balance_wallet_outlined,
              balance == null
                  ? 'Dépenses'
                  : overspent
                  ? 'Budget dépassé de'
                  : 'Budget restant',
              formatEventMoney(balance?.abs() ?? spent),
              valueColor: overspent ? scheme.error : scheme.onPrimary,
            ),
            children: [
              if (data.budget case final budget?)
                _StatRow(
                  Icons.savings_outlined,
                  'Budget',
                  formatEventMoney(budget),
                ),
              if (balance != null)
                _StatRow(
                  Icons.receipt_long_outlined,
                  'Dépenses',
                  formatEventMoney(spent),
                ),
              if (balance != null)
                _StatRow(
                  Icons.balance_outlined,
                  'Solde',
                  formatEventMoney(balance),
                  valueColor: overspent ? scheme.error : scheme.secondary,
                ),
              ?widget.expensesButton,
            ],
          ),
        ] else if (widget.expensesButton != null)
          widget.expensesButton!,
      ],
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.items, this.avatars});
  final Widget? avatars;
  final List<(IconData, String, VoidCallback?)> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, size) {
        final stack =
            size.maxWidth < MediaQuery.textScalerOf(context).scale(252);
        return Flex(
          direction: stack ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: stack
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          spacing: 8,
          children: items.map((item) {
            final (icon, label, action) = item;
            final child = Material(
              color: scheme.secondary.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(13),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: action,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: stack ? 12 : 4,
                  ),
                  child: Flex(
                    mainAxisSize: MainAxisSize.min,
                    direction: stack ? Axis.horizontal : Axis.vertical,
                    spacing: 5,
                    children: [
                      if (icon == Icons.people_alt_outlined && avatars != null)
                        avatars!
                      else
                        Icon(icon, size: 21, color: scheme.secondary),
                      Flexible(
                        child: Text(
                          label,
                          textAlign: stack ? TextAlign.start : TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (stack && action != null)
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: scheme.secondary,
                        ),
                    ],
                  ),
                ),
              ),
            );
            return stack ? child : Expanded(child: child);
          }).toList(),
        );
      },
    );
  }
}

class _Disclosure extends StatelessWidget {
  const _Disclosure({
    required this.expanded,
    required this.onToggle,
    required this.title,
    required this.children,
  });
  final bool expanded;
  final VoidCallback? onToggle;
  final Widget title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: onToggle == null ? null : expanded,
          button: onToggle != null,
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                spacing: 6,
                children: [
                  Expanded(child: title),
                  if (onToggle != null)
                    AnimatedRotation(
                      turns: expanded ? .5 : 0,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 19,
                        color: Theme.of(context).colorScheme.secondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        EventExpansion(
          open: onToggle != null && expanded,
          child: Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: children,
            ),
          ),
        ),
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
