import 'package:material_ui/material_ui.dart';

/// Keep the entire explanation available even when a large text size leaves
/// little space alongside the switch. The whole row toggles the setting.
class RideSwitch extends StatelessWidget {
  const RideSwitch({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    required this.onChanged,
    required this.value,
  });
  final Widget title;
  final Widget? subtitle, leading;
  final ValueChanged<bool>? onChanged;
  final bool value;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final change = onChanged;
    return MergeSemantics(
      child: InkWell(
        onTap: change == null ? null : () => change(!value),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 5, 16, subtitle == null ? 5 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 8,
                children: [
                  if (MediaQuery.textScalerOf(context).scale(14) <= 19)
                    ?leading,
                  Expanded(
                    child: DefaultTextStyle(
                      style: theme.textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w700,
                        color: change == null
                            ? c.onPrimaryContainer
                            : c.onPrimary,
                      ),
                      child: title,
                    ),
                  ),
                  Switch(value: value, onChanged: change),
                ],
              ),
              if (subtitle case final detail?)
                DefaultTextStyle(
                  style: theme.textTheme.bodySmall!.copyWith(
                    fontSize: 13,
                    height: 1.4,
                    color: c.onPrimaryContainer,
                  ),
                  child: detail,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
