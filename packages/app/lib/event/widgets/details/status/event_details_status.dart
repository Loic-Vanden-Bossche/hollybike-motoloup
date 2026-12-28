/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/widgets/event_status.dart';

import '../../../../shared/utils/dates.dart';
import '../../../bloc/event_details_bloc/event_details_bloc.dart';
import '../../../bloc/event_details_bloc/event_details_event.dart';
import '../../../bloc/event_details_bloc/event_details_state.dart';
import '../../../types/event.dart';
import '../../event_dot.dart';

class EventDetailsStatusBadge extends StatelessWidget {
  final void Function()? onAction;
  final String? actionText;
  final bool loading;
  final EventStatusState status;
  final String? message;
  final Event? event;

  const EventDetailsStatusBadge({
    super.key,
    this.loading = false,
    required this.message,
    required this.status,
    this.onAction,
    this.actionText,
    this.event,
  }) : assert(event != null || message != null);

  bool _isLoading(EventDetailsState state) =>
      state is EventOperationInProgress || loading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusColor = eventStatusColor(context, status);
    final club = ClubScope.customOf(context);

    return BlocBuilder<EventDetailsBloc, EventDetailsState>(
      builder: (context, state) {
        final isLoading = _isLoading(state);

        return ClipRRect(
          borderRadius: BorderRadius.circular(club?.radius ?? 22),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(club?.radius ?? 22),
              color: club == null ? null : scheme.primaryContainer,
              gradient: club != null
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        statusColor.withValues(alpha: 0.16),
                        scheme.primary.withValues(alpha: 0.45),
                      ],
                    ),
              border: Border.all(
                color: statusColor.withValues(alpha: 0.28),
                width: 1,
              ),
            ),
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: RideSpacing.inset,
                    vertical: status == EventStatusState.scheduled
                        ? 8
                        : RideSpacing.inset,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final label = _buildStatus(context, statusColor);
                      if (onAction == null || actionText == null) return label;
                      if (status == EventStatusState.scheduled) {
                        // Joining is the primary action, adding a reminder is optional.
                        final reminder = TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: scheme.secondary,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          icon: const Icon(
                            Icons.calendar_month_outlined,
                            size: 18,
                          ),
                          label: Text(
                            actionText!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13),
                          ),
                          onPressed: isLoading ? null : onAction,
                        );
                        if (constraints.maxWidth <
                            MediaQuery.textScalerOf(context).scale(285)) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [label, reminder],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(flex: 2, child: label),
                            Flexible(flex: 3, child: reminder),
                          ],
                        );
                      }
                      final button = FilledButton(
                        onPressed: isLoading ? null : onAction,
                        child: Text(actionText!, textAlign: TextAlign.center),
                      );
                      if (constraints.maxWidth < 440 ||
                          MediaQuery.textScalerOf(context).scale(14) > 16) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [label, const SizedBox(height: 12), button],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: label),
                          const SizedBox(width: 12),
                          button,
                        ],
                      );
                    },
                  ),
                ),
                if (isLoading)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(
                      backgroundColor: statusColor.withValues(alpha: 0.15),
                      valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                      minHeight: 3,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatus(BuildContext context, Color statusColor) {
    final scheme = Theme.of(context).colorScheme;
    final minimalEvent = event?.toMinimalEvent();

    if (minimalEvent == null) {
      return Row(
        children: [
          // Glowing status dot
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: statusColor,
              boxShadow: [
                BoxShadow(
                  color: statusColor.withValues(alpha: 0.55),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              message!,
              style: TextStyle(
                color: scheme.onPrimary.withValues(alpha: 0.88),
                fontSize: 13,
                fontVariations: const [FontVariation.weight(600)],
              ),
              softWrap: true,
            ),
          ),
        ],
      );
    }

    return EventStatusIndicator(
      event: minimalEvent,
      eventStarted: () => _eventStarted(context),
      statusTextBuilder: (status) {
        return Text(
          message ?? fromDateToDuration(minimalEvent.startDate),
          style: TextStyle(
            color: scheme.onPrimary.withValues(alpha: 0.88),
            fontSize: 13,
            fontVariations: const [FontVariation.weight(600)],
          ),
          softWrap: true,
        );
      },
      separatorWidth: 12,
    );
  }

  void _eventStarted(BuildContext context) {
    context.read<EventDetailsBloc>().add(EventStarted());
  }
}
