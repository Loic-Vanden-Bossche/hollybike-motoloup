import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

InputDecoration buildGlassInputDecoration(
  BuildContext context, {
  String? labelText,
  Widget? suffixIcon,
}) {
  final scheme = Theme.of(context).colorScheme;

  final club = ClubScope.customOf(context);
  final radius = BorderRadius.circular(club?.radius ?? 14);
  return InputDecoration(
    labelText: labelText,
    suffixIcon: suffixIcon,
    labelStyle: TextStyle(color: scheme.onPrimary.withValues(alpha: 0.75)),
    filled: true,
    floatingLabelStyle: TextStyle(
      color: scheme.onPrimary,
      fontWeight: FontWeight.w600,
    ),
    fillColor: club == null
        ? scheme.primary.withValues(alpha: 0.66)
        : scheme.primary,
    enabledBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(
        color: scheme.onPrimary.withValues(alpha: club == null ? 0.22 : 0.58),
        width: 1,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(
        color: scheme.secondary.withValues(alpha: 0.85),
        width: 1.4,
      ),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(
        color: scheme.error.withValues(alpha: 0.85),
        width: 1.2,
      ),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(
        color: scheme.error.withValues(alpha: 0.75),
        width: 1.4,
      ),
    ),
    contentPadding: const EdgeInsets.symmetric(
      horizontal: RideSpacing.inset,
      vertical: RideSpacing.inset,
    ),
  );
}
