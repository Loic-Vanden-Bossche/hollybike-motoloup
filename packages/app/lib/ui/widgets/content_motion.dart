import 'package:material_ui/material_ui.dart';

const _duration = Duration(milliseconds: 260);

bool _enabled(BuildContext context) =>
    !MediaQuery.disableAnimationsOf(context) &&
    TickerMode.valuesOf(context).enabled;

/// Reveal newly loaded content without duplicating its state, controllers or
/// semantics. Use a stable revision for changes within the same loaded view.
class ContentReveal extends StatefulWidget {
  const ContentReveal({
    super.key,
    required this.child,
    this.ready = true,
    this.animateOnMount = false,
    this.revision,
    this.resize = false,
    this.alignment = Alignment.topCenter,
  }) : _sliver = false;

  /// Animate a whole result section once, without a controller per list row.
  const ContentReveal.sliver({super.key, required this.child})
    : _sliver = true,
      ready = true,
      animateOnMount = true,
      revision = null,
      resize = false,
      alignment = Alignment.topCenter;

  final bool _sliver;
  final Widget child;
  final bool ready;
  final bool animateOnMount;
  final Object? revision;
  final bool resize;
  final Alignment alignment;

  @override
  State<ContentReveal> createState() => _ContentRevealState();
}

class _ContentRevealState extends State<ContentReveal>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: _duration,
    value: 1,
  );
  late final _progress = _controller.drive(
    CurveTween(curve: Curves.easeOutCubic),
  );
  bool? _animate;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final initial = _animate == null;
    _animate = _enabled(context);
    if (!_animate!) {
      _controller.value = 1;
    } else if (initial && widget.animateOnMount && widget.ready) {
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(ContentReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.ready) {
      if (!_controller.isCompleted) _controller.value = 1;
    } else if (_animate! &&
        (!oldWidget.ready || widget.revision != oldWidget.revision) &&
        !_controller.isAnimating) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget._sliver) {
      return SliverFadeTransition(opacity: _progress, sliver: widget.child);
    }
    final content = FadeTransition(
      opacity: _progress,
      child: AnimatedBuilder(
        animation: _progress,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 6 * (1 - _progress.value)),
          child: child,
        ),
        child: widget.child,
      ),
    );
    // A zero-duration AnimatedSize can mark itself dirty during layout.
    // Keep the wrapper stable when a route is merely covered (TickerMode).
    if (!widget.resize || MediaQuery.disableAnimationsOf(context)) {
      return content;
    }
    return AnimatedSize(
      duration: _duration,
      curve: Curves.easeOutCubic,
      alignment: widget.alignment,
      child: content,
    );
  }
}

/// Fade only the first decoded frame. A synchronous cache hit stays instant.
Widget fadeImageFrame(
  BuildContext context,
  Widget child,
  int? frame,
  bool sync,
) {
  if (sync || !_enabled(context)) return child;
  return AnimatedOpacity(
    duration: const Duration(milliseconds: 210),
    curve: Curves.easeOut,
    opacity: frame == null ? 0 : 1,
    child: child,
  );
}
