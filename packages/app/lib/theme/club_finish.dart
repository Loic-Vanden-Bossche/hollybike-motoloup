import 'package:hollybike/association/types/association.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/club_button_painter.dart';

/// Absent on the original theme, including clubs that only customize colors.
class ClubFinish extends ThemeExtension<ClubFinish> {
  const ClubFinish(this.effect, this.intensity);

  final ClubEffect effect;
  final double intensity;
  static const chromeInk = Color(0xff121c27);
  Color? get buttonInk => effect == ClubEffect.chrome ? chromeInk : null;

  Duration get duration => Duration(
    milliseconds: switch (effect) {
      ClubEffect.none => 0,
      ClubEffect.chrome => 820,
      ClubEffect.virage => 920,
      ClubEffect.grenat => 880,
      ClubEffect.glacier => 740,
      ClubEffect.dune || ClubEffect.foret => 1040,
      ClubEffect.lilas => 1080,
      ClubEffect.rallye => 620,
    },
  );

  @override
  ClubFinish copyWith({ClubEffect? effect, double? intensity}) =>
      ClubFinish(effect ?? this.effect, intensity ?? this.intensity);

  @override
  ClubFinish lerp(ClubFinish? other, double t) =>
      other == null || t < .5 ? this : other;
}

/// A single pass per press. The painter listens to the animation directly,
/// without rebuilding the button label or running tickers while idle.
class ClubButtonSurface extends StatefulWidget {
  const ClubButtonSurface({
    super.key,
    required this.finish,
    required this.shape,
    required this.pressed,
    required this.child,
  });

  final ClubFinish finish;
  final ShapeBorder shape;
  final bool pressed;
  final Widget? child;

  @override
  State<ClubButtonSurface> createState() => _ClubButtonSurfaceState();
}

class _ClubButtonSurfaceState extends State<ClubButtonSurface>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this);
  double _origin = .5;
  bool _reduce = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) _motion.reset();
  }

  @override
  void didUpdateWidget(ClubButtonSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.finish.effect != oldWidget.finish.effect) _motion.reset();
    // Keyboard activation and taps on the padded Material hit target.
    if (widget.pressed && !oldWidget.pressed && !_motion.isAnimating) {
      _play(.5);
    }
  }

  void _play(double origin) {
    if (_reduce) return;
    _origin = origin;
    _motion.duration = widget.finish.duration;
    _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) =>
          _play((event.localPosition.dx / context.size!.width).clamp(0, 1)),
      child: CustomPaint(
        painter: ClubButtonPainter(
          shape: widget.shape,
          effect: widget.finish.effect,
          intensity: widget.finish.intensity,
          action: scheme.secondaryFixed,
          dark: scheme.brightness == Brightness.dark,
          pressed: widget.pressed,
          progress: _motion,
          origin: () => _origin,
        ),
        child: widget.child,
      ),
    );
  }
}
