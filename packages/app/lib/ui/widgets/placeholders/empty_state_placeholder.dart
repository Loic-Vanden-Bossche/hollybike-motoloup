import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

class EmptyStatePlaceholder extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData actionIcon;
  final IconData icon;
  final EdgeInsetsGeometry padding;

  const EmptyStatePlaceholder({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.actionIcon = Icons.add_a_photo_outlined,
    this.icon = Icons.photo_library_outlined,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAction = onAction != null && actionLabel != null;

    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: scheme.primaryContainer.withValues(
          alpha: scheme.isClub ? .9 : .5,
        ),
        border: scheme.isClub
            ? Border.all(color: scheme.outlineVariant.withValues(alpha: .42))
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _EmptyStateIcon(icon: icon),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.onPrimary,
              fontSize: 16,
              fontVariations: const [FontVariation.weight(700)],
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onPrimaryContainer, fontSize: 13),
            ),
          ],
          if (hasAction) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAction,
              icon: Icon(actionIcon, size: 18),
              label: Text(actionLabel!, textAlign: TextAlign.center),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyStateIcon extends StatefulWidget {
  final IconData icon;

  const _EmptyStateIcon({required this.icon});

  @override
  State<_EmptyStateIcon> createState() => _EmptyStateIconState();
}

class _EmptyStateIconState extends State<_EmptyStateIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _scale = CurvedAnimation(parent: _controller, curve: Curves.easeOutBack);
    _fade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final badge = Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.isClub
            ? null
            : scheme.primaryContainer.withValues(alpha: .6),
        gradient: scheme.isClub
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [scheme.secondaryContainer, scheme.tertiaryContainer],
              )
            : null,
        border: Border.all(
          color: scheme.secondary.withValues(alpha: 0.30),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.secondary.withValues(alpha: 0.15),
            blurRadius: 32,
            spreadRadius: 4,
          ),
        ],
      ),
      child: Icon(
        widget.icon,
        size: 30,
        color: scheme.isClub ? scheme.onSecondaryContainer : scheme.secondary,
      ),
    );
    if (MediaQuery.disableAnimationsOf(context)) return badge;
    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(scale: _scale, child: badge),
    );
  }
}
