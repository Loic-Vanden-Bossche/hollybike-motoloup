import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Feedback, training and safety notices share a slot beside the speedometer.
/// Reserve a solid action surface for urgent warnings, even with one club hue.
(Color background, Color foreground) guideBannerColors(
  BuildContext context, {
  required bool day,
  bool urgent = false,
}) {
  final colors = Theme.of(context).colorScheme;
  if (colors.isClub) {
    return urgent
        ? (colors.copper, colors.onCopper)
        : (colors.secondaryContainer, colors.onSecondaryContainer);
  }
  if (urgent) return (const Color(0xffffb36f), const Color(0xff301807));
  return day
      ? (const Color(0xffdaeeea), const Color(0xff133c3a))
      : (const Color(0xff12373c), const Color(0xffb3f6e8));
}
