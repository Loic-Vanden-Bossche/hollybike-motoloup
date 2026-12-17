import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/theme_bloc.dart';

class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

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
        color: scheme.primaryContainer,
        border: Border.all(color: scheme.onPrimary.withValues(alpha: .13)),
      ),
      child: Row(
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
}
