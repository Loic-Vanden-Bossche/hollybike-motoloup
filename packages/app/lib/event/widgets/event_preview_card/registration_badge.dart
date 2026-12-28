import 'dart:async';
import 'dart:math' show min;

import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import '../../types/event_status_state.dart';
import '../../types/minimal_event.dart';

/// Personal seat state, independent of the event's publication and countdown.
class RegistrationBadge extends StatefulWidget {
  final MinimalEvent event;
  const RegistrationBadge({super.key, required this.event});

  @override
  State<RegistrationBadge> createState() => _RegistrationBadgeState();
}

class _RegistrationBadgeState extends State<RegistrationBadge> {
  Timer? _timer;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(RegistrationBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.event != oldWidget.event) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final event = widget.event;
    _expired = false;
    if (event.registration == EventRegistration.joined ||
        event.registration == null) {
      return;
    }
    final start = event.startDate.millisecondsSinceEpoch;
    final deadline = event.registration == EventRegistration.offered
        ? min(event.offerDeadline ?? 0, start)
        : start;
    final remaining = deadline - DateTime.now().millisecondsSinceEpoch;
    _expired = event.status != EventStatusState.scheduled || remaining <= 0;
    if (!_expired) {
      _timer = Timer(
        Duration(milliseconds: remaining),
        () => setState(() => _expired = true),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final status = event.registration;
    if (status == null ||
        _expired ||
        event.status == EventStatusState.canceled) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).colorScheme;
    final (label, icon, tone) = switch (status) {
      EventRegistration.joined => (
        'Inscrit',
        Icons.check_circle_outline,
        colors.secondary,
      ),
      EventRegistration.waiting => (
        'Liste d’attente',
        Icons.hourglass_top_rounded,
        colors.onPrimaryContainer,
      ),
      EventRegistration.offered => (
        'Place à confirmer',
        Icons.confirmation_number_outlined,
        colors.actionInk,
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: tone.withValues(alpha: .12),
        border: Border.all(color: tone.withValues(alpha: .25)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(icon, size: 14, color: tone),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: tone,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
