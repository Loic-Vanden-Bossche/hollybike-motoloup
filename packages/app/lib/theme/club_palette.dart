import 'package:material_ui/material_ui.dart';

/// The API already adapts each seed to the time of day. Derive every surface
/// from the same pair, including the implicit Material 3 backgrounds.
/// Keep in sync with assets/ride_map/club_palette.js.
ColorScheme clubPalette(Brightness brightness, Color first, Color second) {
  final night = brightness == Brightness.dark;
  final a = HSLColor.fromColor(first), b = HSLColor.fromColor(second);
  // For charcoal + a colored action, let the action tint the surfaces.
  // Two deliberately achromatic seeds remain achromatic.
  final hue = a.saturation == 0 ? b : a;
  Color tone(double saturation, double lightness) => HSLColor.fromAHSL(
    1,
    hue.hue,
    hue.saturation == 0 ? 0 : saturation,
    lightness,
  ).toColor();
  final base = night ? tone(.56, .112) : tone(.62, .955);
  final panel = night ? tone(.46, .18) : tone(.64, .993);
  final deep = night ? tone(.62, .078) : tone(.52, .94);
  final text = night ? tone(.85, .96) : tone(.61, .15);

  final onFill = night ? tone(.70, .075) : tone(.65, .997);

  // Keep saturated choices. Lift the steel undertone of very muted seeds
  // (notably Chrome) without adding a hue the club never chose.
  Color vivid(Color seed, HSLColor hsl, bool button) {
    final s = hsl.saturation;
    if (s == 0 || s >= .24) return seed;
    final strength = ((.24 - s) / .08).clamp(0.0, 1.0);
    final target = hsl
        .withSaturation(button ? .78 : .94)
        .withLightness(night ? (button ? .77 : .69) : (button ? .41 : .35));
    return Color.lerp(seed, target.toColor(), strength)!;
  }

  // Use the least favourable surface, also for incomplete or stale caches.
  final background = (night ? panel : deep).computeLuminance() + .05;
  Color readable(Color seed) {
    for (var i = 0; i < 100; i++) {
      final color = i == 0 ? seed : Color.lerp(seed, text, i / 100)!;
      final light = color.computeLuminance() + .05;
      if ((night ? light / background : background / light) >= 4.55) {
        return color;
      }
    }
    return text;
  }

  final muted = readable(night ? tone(.40, .78) : tone(.34, .35));
  final accent = readable(vivid(first, a, false));
  final action = readable(vivid(second, b, true));
  final selection = Color.lerp(panel, accent, night ? .18 : .12)!;
  final onSelection = Color.lerp(accent, text, .52)!;
  return ColorScheme(
    brightness: brightness,
    primary: base,
    onPrimary: text,
    primaryContainer: panel,
    onPrimaryContainer: muted,
    primaryFixed: accent,
    onPrimaryFixed: onFill,
    secondary: accent,
    onSecondary: onFill,
    secondaryFixed: action,
    onSecondaryFixed: onFill,
    secondaryContainer: selection,
    onSecondaryContainer: onSelection,
    tertiary: action,
    onTertiary: onFill,
    tertiaryContainer: Color.lerp(panel, action, .12),
    onTertiaryContainer: Color.lerp(action, text, .36),
    surface: deep,
    surfaceDim: deep,
    surfaceBright: panel,
    surfaceContainerLowest: deep,
    surfaceContainerLow: base,
    surfaceContainer: panel,
    surfaceContainerHigh: Color.lerp(panel, accent, .05),
    surfaceContainerHighest: Color.lerp(panel, accent, .09),
    surfaceTint: accent,
    onSurface: text,
    onSurfaceVariant: Color.lerp(text, muted, .5),
    outline: muted,
    outlineVariant: Color.lerp(panel, accent, .38),
    inverseSurface: text,
    onInverseSurface: base,
    inversePrimary: onFill,
    error: action,
    onError: onFill,
    errorContainer: Color.lerp(panel, action, .14),
    onErrorContainer: text,
  );
}

extension ClubColors on ColorScheme {
  // The fixed primary pair is the club accent. Flutter interpolates schemes
  // as plain ColorScheme instances, including during day/night transitions.
  bool get isClub =>
      primaryFixed == secondary &&
      onPrimaryFixed == onSecondary &&
      primary != secondary;

  // Full-screen photos always need a dark surround, even in light mode.
  Color get photoBackdrop => !isClub
      ? Colors.black
      : brightness == Brightness.dark
      ? surface
      : onPrimary;
  Color get photoInk => !isClub
      ? Colors.white
      : brightness == Brightness.dark
      ? onPrimary
      : primaryContainer;

  /// Same treatment for background decorations and inline artwork. Filtering
  /// at paint time keeps the image cache independent of the current account.
  ColorFilter? get illustrationFilter {
    if (!isClub) return null;
    final dark = brightness == Brightness.dark;
    return clubDuotone(
      dark ? surface : onPrimary,
      Color.lerp(
        secondary,
        dark ? onPrimary : primaryContainer,
        dark ? .45 : .74,
      )!,
    );
  }
}

class ClubIllustration extends StatelessWidget {
  final Widget child;
  const ClubIllustration({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final filter = Theme.of(context).colorScheme.illustrationFilter;
    return filter == null
        ? child
        : ColorFiltered(colorFilter: filter, child: child);
  }
}

/// Replace the inks of a decorative drawing while keeping its lighting,
/// transparency and motion. Leave text and user-supplied media untouched.
ColorFilter clubDuotone(Color shadow, Color light) {
  List<double> channel(double low, double high) {
    final range = high - low;
    return [.2126 * range, .7152 * range, .0722 * range, 0, 255 * low];
  }

  return ColorFilter.matrix([
    ...channel(shadow.r, light.r),
    ...channel(shadow.g, light.g),
    ...channel(shadow.b, light.b),
    0,
    0,
    0,
    1,
    0,
  ]);
}
