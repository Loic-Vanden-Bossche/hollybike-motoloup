import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/theme_bloc.dart';

class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key, this.showLabels = false});
  final bool showLabels;

  static const options = [
    (ThemeMode.light, Icons.light_mode_outlined, 'Clair'),
    (ThemeMode.dark, Icons.dark_mode_outlined, 'Sombre'),
    (ThemeMode.system, Icons.computer_rounded, 'Système'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = context.watch<ThemeBloc>().state;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: showLabels ? scheme.primary : scheme.primaryContainer,
        border: Border.all(color: scheme.onPrimary.withValues(alpha: .13)),
      ),
      child: showLabels
          ? _labelledOptions(context, selected)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (mode, icon, label) in options)
                  IconButton(
                    tooltip: label,
                    isSelected: mode == selected,
                    onPressed: () => context.read<ThemeBloc>().select(mode),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      backgroundColor: mode == selected
                          ? scheme.secondary
                          : Colors.transparent,
                      foregroundColor: mode == selected
                          ? scheme.onSecondary
                          : scheme.onPrimaryContainer,
                    ),
                    icon: TweenAnimationBuilder<double>(
                      key: ValueKey(selected == mode),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      tween: Tween(begin: selected == mode ? -.45 : 0, end: 0),
                      curve: Curves.easeOutCubic,
                      builder: (_, angle, child) =>
                          Transform.rotate(angle: angle, child: child),
                      child: Icon(icon, size: 20),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _labelledOptions(BuildContext context, ThemeMode selected) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth / 3;
        final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
        final vertical = width < 68 * scale;
        final stacked = !vertical && width < 98 * scale;
        final buttons = [
          for (final (mode, icon, label) in options)
            Semantics(
              selected: mode == selected,
              inMutuallyExclusiveGroup: true,
              child: TextButton(
                onPressed: () => context.read<ThemeBloc>().select(mode),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  backgroundColor: mode == selected
                      ? scheme.secondary
                      : Colors.transparent,
                  foregroundColor: mode == selected
                      ? scheme.onSecondary
                      : scheme.onPrimaryContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: theme.textTheme.titleSmall?.copyWith(fontSize: 13),
                ),
                child: Flex(
                  mainAxisSize: MainAxisSize.min,
                  direction: stacked ? Axis.vertical : Axis.horizontal,
                  spacing: stacked ? 4 : 6,
                  children: [Icon(icon, size: 20), Text(label)],
                ),
              ),
            ),
        ];
        return vertical
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: buttons,
              )
            : Row(
                children: [
                  for (final button in buttons) Expanded(child: button),
                ],
              );
      },
    );
  }
}
