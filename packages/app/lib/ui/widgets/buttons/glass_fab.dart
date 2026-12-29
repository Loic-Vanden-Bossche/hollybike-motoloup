/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/club_finish.dart';
import 'package:material_ui/material_ui.dart';

class GlassFab extends StatefulWidget {
  final VoidCallback onPressed;
  final IconData icon;
  final String label;

  const GlassFab({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  @override
  State<GlassFab> createState() => _GlassFabState();
}

class _GlassFabState extends State<GlassFab> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink =
        Theme.of(context).extension<ClubFinish>()?.buttonInk ?? scheme.onCopper;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 140);
    return AnimatedScale(
      scale: _isPressed ? .96 : 1,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          shadows: [
            BoxShadow(
              color: scheme.copper.withValues(alpha: _isPressed ? .15 : .32),
              offset: Offset(0, _isPressed ? 2 : 7),
              blurRadius: _isPressed ? 5 : 17,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: .16),
              offset: const Offset(0, 2),
              blurRadius: _isPressed ? 2 : 5,
            ),
          ],
        ),
        child: Material(
          color: scheme.copper,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed,
            onHighlightChanged: (pressed) =>
                setState(() => _isPressed = pressed),
            splashColor: ink.withValues(alpha: .14),
            child: CopperFinish(
              shape: const StadiumBorder(),
              pressed: _isPressed,
              child: _content(context, ink),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Color ink) {
    final width = MediaQuery.sizeOf(context).width;
    final compact =
        width < 350 ||
        (width < 400 && MediaQuery.textScalerOf(context).scale(14) > 18);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 54),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 16 : 20,
          vertical: 12,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (compact)
              Tooltip(
                message: widget.label,
                child: Icon(widget.icon, size: 22, color: ink),
              )
            else ...[
              Icon(widget.icon, size: 21, color: ink),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  widget.label,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: ink),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
