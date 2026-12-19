import 'package:material_ui/material_ui.dart';

/// Retain the content through the closing animation, then release the subtree
/// (including any map image). Reduced motion skips the transition entirely.
class EventExpansion extends StatelessWidget {
  const EventExpansion({super.key, required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return open ? child : const SizedBox.shrink();
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(end: open ? 1 : 0),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, amount, content) {
        if (amount == 0) return const SizedBox.shrink();
        return IgnorePointer(
          ignoring: !open,
          child: ExcludeSemantics(
            excluding: !open,
            child: ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: amount,
                child: Opacity(opacity: amount, child: content),
              ),
            ),
          ),
        );
      },
    );
  }
}
