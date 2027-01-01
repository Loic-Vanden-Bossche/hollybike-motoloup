import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

/// One field treatment for native inputs, pickers and embedded editors.
InputDecorationThemeData glassInputTheme(ColorScheme c) {
  OutlineInputBorder edge(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  final idle = edge(c.onPrimary.withValues(alpha: .22));
  return InputDecorationThemeData(
    filled: true,
    fillColor: c.primary.withValues(alpha: .66),
    focusColor: c.secondary,
    border: idle,
    enabledBorder: idle,
    disabledBorder: edge(c.onPrimary.withValues(alpha: .12)),
    focusedBorder: edge(c.secondary, 1.6),
    errorBorder: edge(c.error, 1.2),
    focusedErrorBorder: edge(c.error, 1.6),
    errorMaxLines: 4,
    labelStyle: TextStyle(color: c.onPrimary.withValues(alpha: .75)),
    floatingLabelStyle: TextStyle(
      color: c.onPrimary,
      fontWeight: FontWeight.w600,
    ),
    hintStyle: TextStyle(color: c.onPrimaryContainer),
    contentPadding: const EdgeInsets.all(RideSpacing.inset),
  );
}

InputDecoration buildGlassInputDecoration(
  BuildContext context, {
  String? labelText,
  Widget? suffixIcon,
}) => InputDecoration(
  labelText: labelText,
  suffixIcon: suffixIcon,
).applyDefaults(glassInputTheme(Theme.of(context).colorScheme));
