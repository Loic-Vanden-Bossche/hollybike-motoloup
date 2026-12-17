/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:ui';

import 'package:intl/intl.dart';

import 'package:material_ui/material_ui.dart';

import '../../types/event_summary.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/widgets/event_status.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/shared/utils/safe_set_state.dart';

import '../../../shared/utils/dates.dart';
import '../../types/event_status_state.dart';

class EventPreviewCard extends StatefulWidget {
  final MinimalEvent event;
  final void Function(String uniqueKey) onTap;

  const EventPreviewCard({super.key, required this.event, required this.onTap});

  @override
  State<EventPreviewCard> createState() => _EventPreviewCardState();
}

class _EventPreviewCardState extends State<EventPreviewCard> {
  late String _uniqueKey;
  bool _animate = true;

  @override
  void initState() {
    super.initState();
    _uniqueKey = _getUniqueKey();
  }

  @override
  void didUpdateWidget(covariant EventPreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event.id != widget.event.id) {
      _uniqueKey = _getUniqueKey();
      _animate = false;

      Future.delayed(Duration.zero, () {
        safeSetState(() {
          _animate = true;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          constraints: const BoxConstraints(minHeight: 150),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.primary.withValues(alpha: 0.56),
                scheme.primary.withValues(alpha: 0.42),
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
              borderRadius: BorderRadius.circular(22),
              onTap: () => widget.onTap(_uniqueKey),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final mediaWidth = (constraints.maxWidth * .36).clamp(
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

  Widget _buildDetailsPane(BuildContext context, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 2),
        _buildMetaRow(context, scheme),
        const SizedBox(height: 8),
        if (_animate)
          Hero(
            tag: 'event-name-$_uniqueKey',
            flightShuttleBuilder:
                (
                  flightContext,
                  animation,
                  flightDirection,
                  fromHeroContext,
                  toHeroContext,
                ) {
                  final shuttle = (toHeroContext.widget as Hero).child;
                  return Material(
                    color: Colors.transparent,
                    child: ClipRect(
                      child: SizedBox.expand(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: shuttle,
                          ),
                        ),
                      ),
                    ),
                  );
                },
            child: _buildTitle(context, scheme),
          ),
        if (!_animate) _buildTitle(context, scheme),
        const SizedBox(height: 8),
        _buildStatusRow(scheme),
        const SizedBox(height: 10),
        _buildStatsRow(scheme),
      ],
    );
  }

  Widget _buildMediaPane(BuildContext context) {
    final heroMedia = _animate
        ? Hero(
            tag: 'event-image-$_uniqueKey',
            flightShuttleBuilder:
                (
                  flightContext,
                  animation,
                  flightDirection,
                  fromHeroContext,
                  toHeroContext,
                ) {
                  final shuttle = _buildMediaHeroLayer(
                    flightContext,
                    enableDateBlur: false,
                  );

                  if (flightDirection == HeroFlightDirection.pop) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: shuttle,
                    );
                  }

                  return shuttle;
                },
            child: _buildMediaHeroLayer(context, enableDateBlur: true),
          )
        : _buildMediaHeroLayer(context, enableDateBlur: true);

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(fit: StackFit.expand, children: [heroMedia]),
    );
  }

  Widget _buildTitle(BuildContext context, ColorScheme scheme) {
    return Text(
      widget.event.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: scheme.onPrimary,
        fontVariations: const [FontVariation.weight(700)],
        fontSize: 15,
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
            return Text('Annulé', style: style);
          case EventStatusState.pending:
            return Text('En attente', style: style);
          case EventStatusState.now:
            return Text('En cours', style: style);
          case EventStatusState.finished:
            return Text('Terminé', style: style);
          case EventStatusState.scheduled:
            return Text(
              fromDateToDuration(widget.event.startDate),
              style: style,
            );
        }
      },
    );
  }

  Widget _buildDateBadge(BuildContext context, {required bool enableBlur}) {
    final date = widget.event.startDate.toLocal();
    final day = getMinimalDay(date);
    final dayNum = date.day.toString();

    final badgeContent = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: Colors.black.withValues(alpha: 0.35),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            day,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 9,
              fontVariations: [FontVariation.weight(700)],
              letterSpacing: 0.5,
              decoration: TextDecoration.none,
            ),
          ),
          Text(
            dayNum,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontVariations: [FontVariation.weight(800)],
              height: 1.1,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: enableBlur
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: badgeContent,
            )
          : badgeContent,
    );
  }

  Widget _buildImage() {
    return Image(
      image: widget.event.imageProvider,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (context, error, stackTrace) => ColoredBox(
        color: Colors.black.withValues(alpha: 0.25),
        child: const Center(
          child: Icon(Icons.photo, color: Colors.white70, size: 20),
        ),
      ),
    );
  }

  Widget _buildMediaHeroLayer(
    BuildContext context, {
    required bool enableDateBlur,
  }) {
    final scheme = Theme.of(context).colorScheme;

    return Stack(
      fit: StackFit.expand,
      children: [
        _buildImage(),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.10),
                Colors.black.withValues(alpha: 0.48),
              ],
            ),
          ),
        ),
        Positioned(
          left: 8,
          bottom: 8,
          child: Material(
            color: Colors.transparent,
            child: _buildDateBadge(context, enableBlur: enableDateBlur),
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
              color: scheme.surface,
              size: 11,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetaRow(BuildContext context, ColorScheme scheme) {
    return Wrap(
      runSpacing: 6,
      children: [
        _buildChip(
          icon: Icons.schedule_rounded,
          text: _getTimeLabel(),
          color: scheme.onPrimary.withValues(alpha: 0.72),
        ),
        const SizedBox(width: 6),
        BlocBuilder<MyPositionBloc, MyPositionState>(
          builder: (context, posState) {
            if (widget.event.id != posState.eventId) {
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
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (icon, label, value) in metrics)
          Tooltip(
            message: label,
            excludeFromSemantics: true,
            child: Semantics(
              label: '$label, $value',
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: scheme.secondary.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 16,
                      color: scheme.brightness == Brightness.dark
                          ? scheme.secondary
                          : scheme.onPrimary,
                    ),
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
          color: color.withValues(alpha: 0.2),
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
                fontSize: 10,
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

  String _getUniqueKey() {
    return DateTime.now().microsecondsSinceEpoch.toString();
  }
}
