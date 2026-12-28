/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:intl/intl.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/dates.dart';
import '../../types/event_status_state.dart';
import '../../types/event_summary.dart';
import '../../types/minimal_event.dart';
import '../club_date_band.dart';
import '../event_cover.dart';
import '../event_status.dart';
import 'registration_badge.dart';

class EventPreviewCard extends StatefulWidget {
  final MinimalEvent event;
  final void Function(String uniqueKey) onTap;

  const EventPreviewCard({super.key, required this.event, required this.onTap});

  @override
  State<EventPreviewCard> createState() => _EventPreviewCardState();
}

class _EventPreviewCardState extends State<EventPreviewCard> {
  // Distinguish the same event mounted in several tabs.
  static int _nextId = 0;
  final int _instance = _nextId++;
  String get _uniqueKey => 'preview-$_instance-${widget.event.id}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final club = ClubScope.customOf(context);
    final radius = BorderRadius.circular(club?.radius ?? 22);
    final roadbook = club?.roadbook == true;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
        borderRadius: radius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 150),
          decoration: BoxDecoration(
            borderRadius: radius,
            color: club == null ? null : scheme.primaryContainer,
            gradient: club != null
                ? null
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      scheme.primaryContainer.withValues(alpha: .96),
                      scheme.primaryContainer.withValues(alpha: .86),
                    ],
                  ),
            border: Border.all(
              color: scheme.onPrimary.withValues(alpha: 0.12),
              width: 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: radius,
              onTap: () => widget.onTap(_uniqueKey),
              child: Padding(
                padding: roadbook ? EdgeInsets.zero : const EdgeInsets.all(8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (roadbook) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: (constraints.maxWidth * .42).clamp(
                              120.0,
                              184.0,
                            ),
                            child: EventCover(
                              event: widget.event,
                              uniqueKey: _uniqueKey,
                            ),
                          ),
                          ClubDateBand(widget.event.startDate),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                            child: _buildDetailsPane(
                              context,
                              scheme,
                              roadbook: true,
                            ),
                          ),
                        ],
                      );
                    }
                    final scale =
                        MediaQuery.textScalerOf(context).scale(16) / 16;
                    if (constraints.maxWidth < 265 * scale) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: 144,
                            child: _buildMediaPane(context),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
                            child: _buildDetailsPane(context, scheme),
                          ),
                        ],
                      );
                    }
                    final mediaWidth = (constraints.maxWidth * .34).clamp(
                      86.0,
                      148.0,
                    );
                    return Stack(
                      children: [
                        Positioned(
                          top: 0,
                          bottom: 0,
                          left: 0,
                          width: mediaWidth,
                          child: _buildMediaPane(context),
                        ),
                        Padding(
                          padding: EdgeInsets.only(
                            left: mediaWidth + 12,
                            top: 4,
                            bottom: 4,
                          ),
                          child: _buildDetailsPane(context, scheme),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsPane(
    BuildContext context,
    ColorScheme scheme, {
    bool roadbook = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 2),
        if (roadbook)
          Text(widget.event.name, style: Theme.of(context).textTheme.titleLarge)
        else ...[
          _buildMetaRow(context, scheme),
          const SizedBox(height: 8),
          _buildTitle(context, scheme),
        ],
        const SizedBox(height: 8),
        _buildStatusRow(scheme),
        const SizedBox(height: 10),
        _buildStatsRow(scheme),
        if (roadbook) _buildMetaRow(context, scheme, showTime: false),
      ],
    );
  }

  Widget _buildMediaPane(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: _buildMediaLayer(context),
    );
  }

  Widget _buildTitle(BuildContext context, ColorScheme scheme) {
    return Text(
      widget.event.name,
      style: TextStyle(
        color: scheme.onPrimary,
        fontVariations: const [FontVariation.weight(700)],
        fontSize: 16,
        height: 1.15,
      ),
    );
  }

  Widget _buildStatusRow(ColorScheme scheme) {
    final style = TextStyle(
      color: scheme.onPrimary.withValues(alpha: 0.8),
      fontSize: 12,
      fontVariations: const [FontVariation.weight(500)],
    );

    return EventStatusIndicator(
      event: widget.event,
      separatorWidth: 5,
      statusTextBuilder: (status) {
        switch (status) {
          case EventStatusState.canceled:
            return Text('Annulée', style: style);
          case EventStatusState.pending:
            return Text('Brouillon', style: style);
          case EventStatusState.now:
            return Text('En cours', style: style);
          case EventStatusState.finished:
            return Text('Terminée', style: style);
          case EventStatusState.scheduled:
            return Text(
              fromDateToDuration(widget.event.startDate),
              style: style,
            );
        }
      },
    );
  }

  Widget _buildDateBadge(BuildContext context) {
    final date = widget.event.startDate.toLocal();
    final day = getMinimalDay(date);
    final dayNum = date.day.toString();

    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: scheme.primaryContainer.withValues(alpha: .96),
        border: Border.all(
          color: scheme.secondary.withValues(alpha: .18),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            day.toUpperCase(),
            style: TextStyle(
              color: scheme.secondary,
              fontSize: 10,
              fontVariations: const [FontVariation.weight(700)],
              letterSpacing: 0.5,
              decoration: TextDecoration.none,
            ),
          ),
          Text(
            dayNum,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 18,
              fontVariations: const [FontVariation.weight(800)],
              height: 1.1,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMediaLayer(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Stack(
      fit: StackFit.expand,
      children: [
        EventCover(event: widget.event, uniqueKey: _uniqueKey),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.10),
                Colors.black.withValues(alpha: 0.20),
              ],
            ),
          ),
        ),
        Positioned(
          left: 8,
          bottom: 8,
          child: Material(
            color: Colors.transparent,
            child: _buildDateBadge(context),
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.secondary.withValues(alpha: 0.8),
            ),
            child: Icon(
              Icons.arrow_outward_rounded,
              color: scheme.onSecondary,
              size: 11,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetaRow(
    BuildContext context,
    ColorScheme scheme, {
    bool showTime = true,
  }) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showTime)
          _buildChip(
            icon: Icons.schedule_rounded,
            text: _getTimeLabel(),
            color: scheme.onPrimaryContainer,
          ),
        if (widget.event.registration != null)
          Padding(
            padding: EdgeInsets.only(top: showTime ? 0 : 8),
            child: RegistrationBadge(event: widget.event),
          ),
        BlocSelector<MyPositionBloc, MyPositionState, bool>(
          selector: (state) =>
              state.isRunning && widget.event.id == state.eventId,
          builder: (context, live) {
            if (!live) {
              return const SizedBox.shrink();
            }
            return _buildChip(
              icon: Icons.location_on_rounded,
              text: 'En direct',
              color: scheme.secondary,
            );
          },
        ),
      ],
    );
  }

  Widget _buildStatsRow(ColorScheme scheme) {
    final metrics = [
      if (widget.event.distance != null)
        (
          Icons.route_rounded,
          'Distance',
          _formatDistance(widget.event.distance!),
        ),
      (
        Icons.people_alt_rounded,
        'Participants',
        widget.event.participantsCount.toString(),
      ),
      if (widget.event.budget != null)
        (
          Icons.account_balance_wallet_rounded,
          'Budget',
          formatEventMoney(widget.event.budget!),
        ),
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        for (final (icon, label, value) in metrics)
          Tooltip(
            message: label,
            excludeFromSemantics: true,
            child: Semantics(
              label: '$label, $value',
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: scheme.secondary),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      value,
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildChip({
    required IconData icon,
    required String text,
    required Color color,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(50),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(50),
          color: color.withValues(alpha: 0.07),
          border: Border.all(color: color.withValues(alpha: 0.24), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
            Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontVariations: const [FontVariation.weight(650)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getTimeLabel() {
    final date = widget.event.startDate.toLocal();
    final hours = date.hour.toString().padLeft(2, '0');
    final minutes = date.minute.toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  String _formatDistance(int distance) {
    if (distance < 1000) return '$distance m';
    return "${NumberFormat('#,##0.#', 'fr_FR').format(distance / 1000)} km";
  }
}
