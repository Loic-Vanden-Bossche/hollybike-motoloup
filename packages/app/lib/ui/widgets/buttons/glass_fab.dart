/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/holly_theme.dart';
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
    final compact =
        MediaQuery.sizeOf(context).width < 350 &&
        widget.icon == Icons.add_rounded;
    return AnimatedScale(
      scale: _isPressed ? 0.96 : 1,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      child: Material(
        color: scheme.copper,
        shadowColor: scheme.copper.withValues(alpha: .4),
        elevation: _isPressed ? 1 : 5,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onPressed,
          onHighlightChanged: (pressed) => setState(() => _isPressed = pressed),
          splashColor: scheme.onCopper.withValues(alpha: .14),
          child: ConstrainedBox(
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
                      child: Icon(
                        widget.icon,
                        size: 22,
                        color: scheme.onCopper,
                      ),
                    )
                  else ...[
                    Icon(widget.icon, size: 21, color: scheme.onCopper),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.label,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: scheme.onCopper),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
