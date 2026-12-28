import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';

/// One surface per task, with full-width touch targets and no fixed row height.
class RideActions extends StatelessWidget {
  final List<Widget> children;
  const RideActions({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final club = ClubScope.customOf(context);
    return Material(
      color: colors.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(club?.radius ?? 20),
        side: BorderSide(color: colors.onPrimary.withValues(alpha: .10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 60,
                endIndent: RideSpacing.inset,
                color: colors.onPrimary.withValues(alpha: .09),
              ),
            child,
          ],
        ],
      ),
    );
  }
}

class RideAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? detail;
  final Widget? trailing;

  const RideAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.detail,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final club = ClubScope.customOf(context);
    final c = theme.colorScheme;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            spacing: RideSpacing.gap,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.secondary.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(club?.radius ?? 12),
                ),
                child: Icon(icon, size: 20, color: c.secondary),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 3,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: c.onPrimary,
                      ),
                    ),
                    if (detail != null)
                      DefaultTextStyle(
                        style: theme.textTheme.bodySmall!.copyWith(
                          fontSize: 13,
                          height: 1.35,
                          color: c.onPrimaryContainer,
                        ),
                        child: detail!,
                      ),
                  ],
                ),
              ),
              trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    color: c.onPrimaryContainer,
                    size: 20,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
