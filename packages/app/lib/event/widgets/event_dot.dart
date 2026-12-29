/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/widgets/pulsing_dot.dart';
import 'package:hollybike/event/widgets/static_dot.dart';

import '../../theme/holly_theme.dart';
import '../types/event_status_state.dart';

Color eventStatusColor(ColorScheme scheme, EventStatusState status) =>
    switch (status) {
      EventStatusState.canceled => scheme.error,
      EventStatusState.pending => scheme.tertiary,
      EventStatusState.now => scheme.secondary,
      EventStatusState.finished => scheme.onPrimaryContainer,
      EventStatusState.scheduled => HollyTheme.scheduled(scheme.brightness),
    };

class EventDot extends StatelessWidget {
  final EventStatusState status;
  final double size;

  const EventDot({super.key, required this.status, this.size = 13});

  @override
  Widget build(BuildContext context) {
    final color = eventStatusColor(Theme.of(context).colorScheme, status);

    if (status == EventStatusState.now &&
        !MediaQuery.disableAnimationsOf(context)) {
      return PulsingDot(size: size, color: color);
    }

    return StaticDot(size: size, color: color);
  }
}
