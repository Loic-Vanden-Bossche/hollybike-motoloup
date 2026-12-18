import 'package:material_ui/material_ui.dart';

const pageEnter = Duration(milliseconds: 220);
const pageExit = Duration(milliseconds: 170);

/// Keep the navigation bar stationary between sibling destinations.
Widget tabTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  return FadeTransition(
    opacity: animation.drive(CurveTween(curve: Curves.easeInOut)),
    child: child,
  );
}

/// Drive both properties from the route so reversing mid-flight is continuous.
Widget pageTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  final progress = animation.drive(CurveTween(curve: Curves.easeOutCubic));
  return FadeTransition(
    opacity: progress,
    child: SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, .018),
        end: Offset.zero,
      ).animate(progress),
      child: child,
    ),
  );
}
