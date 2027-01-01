import 'package:material_ui/material_ui.dart';

import 'glass_bottom_modal.dart';

/// The body owns scrolling so long lists can build lazily. The shell handles
/// system insets once, including when a search field opens the keyboard.
Future<T?> showRideSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool enableDrag = true,
  EdgeInsets contentPadding = const EdgeInsets.fromLTRB(14, 0, 14, 12),
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x99061118),
    elevation: 0,
    constraints: const BoxConstraints(maxWidth: 600),
    sheetAnimationStyle: reduced
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 260),
            reverseDuration: Duration(milliseconds: 190),
          ),
    builder: (sheet) {
      final bottom = MediaQuery.viewInsetsOf(sheet).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: MediaQuery.removeViewInsets(
          context: sheet,
          removeBottom: true,
          child: GlassBottomModal(
            blur: false,
            showGrabber: enableDrag,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            contentPadding: contentPadding.copyWith(
              top: contentPadding.top + 10,
            ),
            maxContentHeight: MediaQuery.sizeOf(sheet).height * .87,
            child: Material(
              type: MaterialType.transparency,
              child: Builder(builder: builder),
            ),
          ),
        ),
      );
    },
  );
}

/// Keep the action reachable while the fields scroll above the keyboard.
/// In a very short viewport, let the action scroll with the fields too.
/// The scroll view never moves in the tree, preserving focus and input.
class RideSheetForm extends StatelessWidget {
  const RideSheetForm({
    super.key,
    required this.title,
    required this.icon,
    this.subtitle,
    required this.children,
    required this.footer,
  });

  final String title;
  final IconData icon;
  final String? subtitle;
  final List<Widget> children;
  final Widget footer;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context);
      final pin = box.maxHeight >= 130 + scale.scale(90);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  RideSheetHeader(title: title, icon: icon, subtitle: subtitle),
                  const SizedBox(height: 4),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    spacing: 14,
                    children: [...children, if (!pin) footer],
                  ),
                ],
              ),
            ),
          ),
          if (pin)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 12, 2, 4),
              child: footer,
            ),
        ],
      );
    },
  );
}

class RideSheetHeader extends StatelessWidget {
  const RideSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (_, box) {
          final compact =
              box.maxWidth < MediaQuery.textScalerOf(context).scale(285);
          final heading = Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: c.onPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 20,
                height: 1.16,
              ),
            ),
          );
          final caption = subtitle == null
              ? null
              : Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onPrimaryContainer,
                    fontSize: 13,
                  ),
                );
          final close = IconButton(
            tooltip: 'Fermer',
            style: IconButton.styleFrom(
              backgroundColor: c.onPrimary.withValues(alpha: .07),
              foregroundColor: c.onPrimary,
            ),
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close_rounded, size: 21),
          );
          if (compact && caption != null) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Expanded(child: heading),
                    ?trailing,
                    close,
                  ],
                ),
                caption,
              ],
            );
          }
          return Row(
            spacing: 8,
            children: [
              if (icon != null && !compact)
                RideIconTile(icon!, highlighted: true),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [heading, ?caption],
                ),
              ),
              ?trailing,
              close,
            ],
          );
        },
      ),
    );
  }
}

/// One full-width target with enough room for names, metadata and large type.
class RideSheetOption extends StatelessWidget {
  const RideSheetOption({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.icon,
    this.leading,
    this.trailing,
    this.selected = false,
  });

  final String title;
  final VoidCallback? onTap;
  final String? subtitle;
  final IconData? icon;
  final Widget? leading, trailing;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final muted = c.onPrimaryContainer;
    final disabled = onTap == null && !selected;
    final graphic = leading ?? (icon == null ? null : RideIconTile(icon!));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: selected ? true : null,
        button: onTap != null,
        child: Material(
          color: selected ? c.secondaryContainer : c.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected
                  ? c.secondary.withValues(alpha: .64)
                  : c.outlineVariant.withValues(alpha: .25),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    ?graphic,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 3,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              height: 1.24,
                              fontSize: 15,
                              color: disabled ? muted : c.onPrimary,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (trailing != null)
                      trailing!
                    else if (!disabled)
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.chevron_right_rounded,
                        color: selected ? c.secondary : muted,
                        size: 21,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RideIconTile extends StatelessWidget {
  const RideIconTile(this.icon, {super.key, this.highlighted = false});
  final IconData icon;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: highlighted ? 42 : 36,
      height: highlighted ? 42 : 36,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(highlighted ? 14 : 12),
        color: c.secondary.withValues(alpha: .12),
      ),
      child: Icon(icon, size: highlighted ? 23 : 20, color: c.secondary),
    );
  }
}

class RideSheetSearch extends StatefulWidget {
  const RideSheetSearch({
    super.key,
    required this.hint,
    required this.onChanged,
    this.label,
    this.trailing,
    this.controller,
    this.autofocus = false,
  });
  final String hint;
  final bool autofocus;
  final String? label;
  final ValueChanged<String> onChanged;
  final Widget? trailing;
  final TextEditingController? controller;

  @override
  State<RideSheetSearch> createState() => _RideSheetSearchState();
}

class _RideSheetSearchState extends State<RideSheetSearch> {
  final _local = TextEditingController();

  @override
  void dispose() {
    _local.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final controller = widget.controller ?? _local;
    final shape = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c.outlineVariant.withValues(alpha: .44)),
    );
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: ValueListenableBuilder(
            valueListenable: controller,
            builder: (_, value, _) => TextField(
              controller: controller,
              autofocus: widget.autofocus,
              onChanged: widget.onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(color: c.onPrimary, fontSize: 15),
              decoration: InputDecoration(
                filled: true,
                fillColor: c.primary,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 12,
                ),
                labelText: widget.label,
                hintText: widget.hint,
                hintStyle: TextStyle(color: c.onPrimaryContainer),
                enabledBorder: shape,
                focusedBorder: shape.copyWith(
                  borderSide: BorderSide(color: c.secondary, width: 1.5),
                ),
                prefixIcon: Icon(Icons.search_rounded, color: c.secondary),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Effacer',
                        icon: const Icon(Icons.backspace_outlined, size: 20),
                        onPressed: () {
                          controller.clear();
                          widget.onChanged('');
                        },
                      ),
              ),
            ),
          ),
        ),
        ?widget.trailing,
      ],
    );
  }
}
