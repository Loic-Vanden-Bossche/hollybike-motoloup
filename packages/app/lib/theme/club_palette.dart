import 'dart:math' as math;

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
  // Equal HSL lightness makes greens glow and violets recede. Keep each
  // hue, but place each surface at a consistent perceived brightness.
  // Very small RGB differences in near-grey seeds must stay subtle.
  final strength = (hue.saturation / .06).clamp(0.0, 1.0);
  Color tone(double saturation, double lightness) =>
      HSLColor.fromAHSL(1, hue.hue, saturation * strength, lightness).toColor();

  Color toneAt(double saturation, double target) {
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 10; i++) {
      final mid = (low + high) / 2;
      if (tone(saturation, mid).computeLuminance() < target) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return tone(saturation, (low + high) / 2);
  }

  final base = night ? toneAt(.42, .0075) : toneAt(.46, .89);
  final panel = night ? toneAt(.34, .016) : tone(.48, .993);
  final deep = night ? toneAt(.48, .0038) : toneAt(.38, .84);
  final text = night ? tone(.64, .96) : tone(.44, .15);
  // Keep the club hue in captions, reserving stronger color for selections.
  final muted = night ? toneAt(.11, .51) : toneAt(.10, .09);
  final onFill = night ? tone(.70, .075) : tone(.65, .997);

  // Keep saturated choices. Lift the steel undertone of very muted seeds
  // (notably Chrome) without adding a hue the club never chose.
  Color vivid(Color seed, HSLColor hsl, bool button) {
    final s = hsl.saturation;
    if (s == 0 || s >= .24) return seed;
    final lift = ((.24 - s) / .08).clamp(0.0, (s / .06).clamp(0.0, 1.0));
    final target = hsl
        .withSaturation(button ? .78 : .94)
        .withLightness(night ? (button ? .77 : .69) : (button ? .41 : .35));
    return Color.lerp(seed, target.toColor(), lift)!;
  }

  // Use the least favourable surface, also for incomplete or stale caches.
  final background = (night ? panel : deep).computeLuminance() + .05;
  Color readable(Color seed) {
    for (var i = 0; i < 100; i++) {
      final color = i == 0 ? seed : Color.lerp(seed, text, i / 100)!;
      final light = color.computeLuminance() + .05;
      if ((night ? light / background : background / light) < 4.55) continue;
      // Badges and controls can tint a card below the label.
      final wash = Color.lerp(panel, color, .12)!.computeLuminance() + .05;
      if ((night ? light / wash : wash / light) >= 4.55) return color;
    }
    return text;
  }

  final pair = first != second;
  Color selectionColor(Color seed) {
    if (!pair) return seed;
    final saturation = HSLColor.fromColor(seed).saturation;
    final floor = night ? .67 : .70;
    final lift = saturation > 0 && saturation < floor;
    // Keep near-white and near-black selections away from the body text.
    final light = seed.computeLuminance();
    final boost = lift ? math.min(.124, light * 1.5) : 0.0;
    final target = night
        ? math.min(.48, light)
        : math.max(.078, math.max(light, boost));
    if (!lift && target == light) return seed;
    return toneAt(lift ? floor : saturation, target);
  }

  final accent = readable(selectionColor(vivid(first, a, false)));
  Color buttonColor(Color fill) {
    if (!pair) return fill;
    // Fade out the treatment when either RGB distance or luminance
    // separates the roles. Distances use the same 8-bit scale as the picker.
    double distance(Color color) {
      final dr = accent.r - color.r,
          dg = accent.g - color.g,
          db = accent.b - color.b;
      return 255 * math.sqrt(dr * dr + dg * dg + db * db);
    }

    final ratio =
        (accent.computeLuminance() + .05) / (fill.computeLuminance() + .05);
    const gap = 46;
    final proximity = math
        .min(
          2 - distance(fill) / gap,
          (1.36 - math.max(ratio, 1 / ratio)) / .15,
        )
        .clamp(0.0, 1.0);
    if (proximity <= 0) return fill;
    // Some custom pairs converge before separating again. Also check the
    // weighted channel differences in approximate linear light. In dark
    // greens, a large difference in the red channel can be barely visible.
    double delta(double x, double y) {
      final d = x * x - y * y;
      return d * d;
    }

    final end = night ? Colors.white : Colors.black;
    for (var t = proximity * (night ? .22 : .32); t < 1; t += .04) {
      final color = Color(Color.lerp(fill, end, t)!.toARGB32());
      if (distance(color) < gap) continue;
      final separation =
          .2126 * delta(color.r, accent.r) +
          .7152 * delta(color.g, accent.g) +
          .0722 * delta(color.b, accent.b);
      if (separation >= .065 * .065) return color;
    }
    return end;
  }

  final action = buttonColor(readable(vivid(second, b, true)));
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
