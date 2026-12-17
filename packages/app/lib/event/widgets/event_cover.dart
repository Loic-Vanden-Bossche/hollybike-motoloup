import 'package:hollybike/event/types/minimal_event.dart';
import 'package:material_ui/material_ui.dart';

// Finish fading the page before the shared photo reveals the title.
Widget eventDetailsTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  return FadeTransition(
    opacity: animation.drive(
      CurveTween(curve: const Interval(0, .62, curve: Curves.easeOutCubic)),
    ),
    child: child,
  );
}

/// Only the photograph travels. Text stays in its own layout on both routes.
class EventCover extends StatelessWidget {
  final MinimalEvent event;
  final String uniqueKey;
  final bool animate;
  final Widget? foreground;

  const EventCover({
    super.key,
    required this.event,
    required this.uniqueKey,
    this.animate = true,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final photo = Image(
      image: event.imageProvider,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => const ColoredBox(
        color: Color(0xff183139),
        child: Center(
          child: Icon(Icons.landscape_outlined, color: Colors.white70),
        ),
      ),
    );
    final overlay = foreground;
    final content = overlay == null
        ? photo
        : Stack(
            children: [
              Positioned.fill(child: photo),
              overlay,
            ],
          );
    if (!animate || MediaQuery.disableAnimationsOf(context)) return content;

    // The detail side supplies the shuttle in both directions. Lay the title
    // out at its final width so line breaks never change during the flight.
    Widget shuttle(
      BuildContext context,
      Animation<double> animation,
      HeroFlightDirection direction,
      BuildContext from,
      BuildContext to,
    ) {
      final size = MediaQuery.sizeOf(context);
      return AnimatedBuilder(
        animation: animation,
        child: Stack(
          fit: StackFit.expand,
          children: [
            photo,
            FadeTransition(
              opacity: animation.drive(
                CurveTween(
                  curve: const Interval(.60, 1, curve: Curves.easeOutCubic),
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomLeft,
                child: SizedBox(
                  width: size.width,
                  child: Material(
                    type: MaterialType.transparency,
                    child: overlay,
                  ),
                ),
              ),
            ),
          ],
        ),
        builder: (_, child) => ClipRRect(
          borderRadius: BorderRadius.circular(16 * (1 - animation.value)),
          child: child,
        ),
      );
    }

    return Hero(
      tag: 'event-image-$uniqueKey',
      flightShuttleBuilder: overlay == null ? null : shuttle,
      child: content,
    );
  }
}
