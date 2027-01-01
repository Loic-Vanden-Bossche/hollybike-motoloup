/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

class GlassPopupMenuButton<T> extends StatelessWidget {
  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T>? onSelected;
  final String? tooltip;
  final Widget? icon;
  final Widget? child;
  final Offset offset;
  final PopupMenuPosition position;
  final bool enabled;
  final EdgeInsetsGeometry padding;
  final BoxConstraints? constraints;

  const GlassPopupMenuButton({
    super.key,
    required this.itemBuilder,
    this.onSelected,
    this.tooltip,
    this.icon,
    this.child,
    this.offset = Offset.zero,
    this.position = PopupMenuPosition.under,
    this.enabled = true,
    this.padding = const EdgeInsets.all(8),
    this.constraints,
  }) : assert(child == null || icon == null);

  @override
  Widget build(BuildContext context) {
    final trigger =
        child ??
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: padding,
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: icon ?? const GlassPopupMenuTriggerIcon(),
            ),
          ),
        );

    final wrappedTrigger = Tooltip(
      message: tooltip ?? MaterialLocalizations.of(context).showMenuTooltip,
      child: Semantics(button: true, enabled: enabled, child: trigger),
    );

    return InkWell(
      borderRadius: BorderRadius.circular(child == null ? 24 : 14),
      onTap: !enabled
          ? null
          : () async {
              final box = context.findRenderObject() as RenderBox;
              final anchor =
                  box.localToGlobal(
                    Offset(
                      0,
                      position == PopupMenuPosition.under ? box.size.height : 0,
                    ),
                  ) +
                  offset;
              final selected = await showGlassPopupMenu<T>(
                context: context,
                position: RelativeRect.fromLTRB(anchor.dx, anchor.dy, 0, 0),
                items: itemBuilder(context),
                constraints: constraints,
                positionMode: position,
              );
              if (context.mounted && selected != null) {
                onSelected?.call(selected);
              }
            },
      child: wrappedTrigger,
    );
  }
}

Future<T?> showGlassPopupMenu<T>({
  required BuildContext context,
  required RelativeRect position,
  required List<PopupMenuEntry<T>> items,
  BoxConstraints? constraints,
  PopupMenuPosition positionMode = PopupMenuPosition.under,
}) {
  return showGeneralDialog<T?>(
    context: context,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierDismissible: true,
    barrierColor: Theme.of(context).colorScheme.shadow.withValues(alpha: .18),
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return _GlassPopupOverlay<T>(
        anchor: position,
        items: items,
        constraints: constraints,
        positionMode: positionMode,
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
        child: child,
      );
    },
  );
}

PopupMenuItem<T> glassPopupMenuItem<T>({
  Key? key,
  required T value,
  String? label,
  IconData? icon,
  Color? color,
  Widget? child,
  VoidCallback? onTap,
}) {
  assert(label != null || child != null, 'label or child must be provided');

  return PopupMenuItem<T>(
    key: key,
    value: value,
    onTap: onTap,
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: _GlassPopupMenuItemBody(
      label: label,
      icon: icon,
      color: color,
      child: child,
    ),
  );
}

class GlassPopupMenuTriggerIcon extends StatelessWidget {
  final IconData icon;
  final double iconSize;
  final EdgeInsets padding;

  const GlassPopupMenuTriggerIcon({
    super.key,
    this.icon = Icons.more_horiz_rounded,
    this.iconSize = 16,
    this.padding = const EdgeInsets.all(7),
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.55),
        shape: BoxShape.circle,
        border: Border.all(
          color: scheme.onPrimary.withValues(alpha: 0.12),
          width: 1,
        ),
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: scheme.onPrimary.withValues(alpha: 0.68),
      ),
    );
  }
}

class _GlassPopupMenuItemBody extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final Color? color;
  final Widget? child;

  const _GlassPopupMenuItemBody({
    this.label,
    this.icon,
    this.color,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final itemColor = color ?? scheme.onPrimary;
    final style = Theme.of(context).textTheme.labelLarge!.copyWith(
      color: itemColor,
      fontSize: 14,
      fontVariations: const [FontVariation.weight(560)],
    );

    return IconTheme(
      data: IconThemeData(color: itemColor, size: 18),
      child: DefaultTextStyle(
        style: style,
        child:
            child ??
            Row(
              children: [
                if (icon != null) ...[Icon(icon), const SizedBox(width: 10)],
                Flexible(child: Text(label!)),
              ],
            ),
      ),
    );
  }
}

class _GlassPopupOverlay<T> extends StatelessWidget {
  final RelativeRect anchor;
  final List<PopupMenuEntry<T>> items;
  final BoxConstraints? constraints;
  final PopupMenuPosition positionMode;

  const _GlassPopupOverlay({
    required this.anchor,
    required this.items,
    this.constraints,
    required this.positionMode,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final scheme = Theme.of(context).colorScheme;
    final inset = media.padding + media.viewInsets + const EdgeInsets.all(8);
    final gap = positionMode == PopupMenuPosition.under ? 8.0 : 0.0;
    return Padding(
      padding: inset,
      child: CustomSingleChildLayout(
        delegate: _MenuPosition(
          Offset(anchor.left - inset.left, anchor.top + gap - inset.top),
          constraints ?? const BoxConstraints(minWidth: 180, maxWidth: 280),
        ),
        child: Material(
          color: scheme.primaryContainer,
          surfaceTintColor: Colors.transparent,
          elevation: 6,
          shadowColor: scheme.shadow.withValues(alpha: .16),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: scheme.onPrimary.withValues(alpha: .14)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Semantics(
              role: SemanticsRole.menu,
              container: true,
              explicitChildNodes: true,
              label: MaterialLocalizations.of(context).popupMenuLabel,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: items,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Let Flutter measure wrapped menu items before placing the pop-up. The parent
/// has already removed display cutouts, system bars and the keyboard.
class _MenuPosition extends SingleChildLayoutDelegate {
  final Offset anchor;
  final BoxConstraints bounds;

  const _MenuPosition(this.anchor, this.bounds);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      bounds.enforce(constraints.loosen());

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    anchor.dx.clamp(0, size.width - childSize.width),
    anchor.dy.clamp(0, size.height - childSize.height),
  );

  @override
  bool shouldRelayout(_MenuPosition old) =>
      anchor != old.anchor || bounds != old.bounds;
}
