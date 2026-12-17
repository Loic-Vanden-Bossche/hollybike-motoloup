import 'package:material_ui/material_ui.dart';

Widget mapTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  return FadeTransition(
    opacity: animation.drive(CurveTween(curve: Curves.easeInOutCubic)),
    child: child,
  );
}

/// Create the native view after the entrance transition. Once mounted, keep
/// the same surface throughout the exit gesture, even if it's cancelled.
class MapSurface extends StatefulWidget {
  final Animation<double>? transition;
  final double target;
  final bool loading;
  final Widget child;
  final String? loadingLabel;

  const MapSurface({
    super.key,
    required this.transition,
    this.target = 1,
    required this.loading,
    required this.child,
    this.loadingLabel,
  });

  @override
  State<MapSurface> createState() => _MapSurfaceState();
}

class _MapSurfaceState extends State<MapSurface> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _watchTransition();
  }

  @override
  void didUpdateWidget(MapSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_ready &&
        (oldWidget.transition != widget.transition ||
            oldWidget.target != widget.target)) {
      oldWidget.transition?.removeListener(_onFrame);
      _watchTransition();
    }
  }

  void _watchTransition() {
    final transition = widget.transition;
    _ready = transition == null;
    if (transition == null) return;
    transition.addListener(_onFrame);
    // Hero measures the destination offstage at value 1 for one frame.
    // Wait for that layout to end before trusting an already complete route.
    if (transition.value == widget.target) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_ready && widget.transition == transition) _onFrame();
      });
    }
  }

  void _onFrame() {
    if (widget.transition!.value != widget.target) return;
    widget.transition!.removeListener(_onFrame);
    setState(() => _ready = true);
  }

  @override
  void dispose() {
    if (!_ready) widget.transition?.removeListener(_onFrame);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _ready ? widget.child : const SizedBox.shrink(),
        IgnorePointer(
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            switchOutCurve: Curves.easeInOut,
            child: !_ready || widget.loading
                ? ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          if (widget.loadingLabel case final label?) ...[
                            const SizedBox(height: 16),
                            Text(label),
                          ],
                        ],
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}
