import 'package:hollybike/association/types/association.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final first = a.computeLuminance() + .05;
  final second = b.computeLuminance() + .05;
  return first > second ? first / second : second / first;
}

/// Secondary is the selection color. Its fixed pair is reserved for primary actions.
extension RideColors on ColorScheme {
  Color get copper => secondaryFixed;
  Color get onCopper => onSecondaryFixed;

  /// A bright button fill can disappear when used as text on a light card.
  Color get actionInk =>
      _contrast(copper, primary) >= 4.5 &&
          _contrast(copper, primaryContainer) >= 4.5
      ? copper
      : secondary;
}

/// A narrow highlight along the top edge and a shaded lower lip.
/// The transparent layer preserves the Material ink, focus and pressed states.
class CopperFinish extends StatelessWidget {
  static const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(14)),
  );
  const CopperFinish({
    super.key,
    this.shape = buttonShape,
    required this.child,
  });
  final ShapeBorder shape;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, .055, .50, .95, 1],
          colors: [
            Color(0x42ffffff),
            Color(0x18ffffff),
            Color(0x00ffffff),
            Color(0x140e0802),
            Color(0x300e0802),
          ],
        ),
      ),
      child: child,
    );
  }
}

/// Virage. See packages/frontend/src/theme/palette.ts for the web equivalents.
abstract final class HollyTheme {
  static Color scheduled(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xff90bfff)
      : const Color(0xff215fad);
  static Color gallery(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xffc5afff)
      : const Color(0xff72569e);
  static final light = _build(Brightness.light);
  static final dark = _build(Brightness.dark);

  static ThemeData forClub(Brightness brightness, Association? association) =>
      club(
        brightness,
        brightness == Brightness.dark ? association?.night : association?.day,
        association: association,
      );

  static ThemeData club(
    Brightness brightness,
    Map<String, String>? colors, {
    Association? association,
  }) {
    Color? read(String key) {
      final hex = colors?[key];
      if (hex == null || !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(hex)) {
        return null;
      }
      return Color(0xff000000 | int.parse(hex.substring(1), radix: 16));
    }

    final accent = read('accent'), action = read('action');
    if (association?.custom == true) {
      return _build(
        brightness,
        accent: accent,
        button: action,
        foreground: read('onAction'),
        custom: association,
      );
    }
    if (accent == null && action == null) {
      return brightness == Brightness.light ? light : dark;
    }
    return _build(brightness, accent: accent, button: action);
  }

  static ThemeData _build(
    Brightness brightness, {
    Color? accent,
    Color? button,
    Color? foreground,
    Association? custom,
  }) {
    final night = brightness == Brightness.dark;
    Color tone(int day, int dark) => Color(night ? dark : day);
    final roadbook = custom?.roadbook == true;
    final base = custom == null
        ? tone(0xffeff5f4, 0xff0a151c)
        : tone(0xfff5f2e9, 0xff101112);
    final card = custom == null
        ? tone(0xffffffff, 0xff13252e)
        : tone(0xffffffff, 0xff232425);
    final ink = custom == null
        ? tone(0xff132e36, 0xffecf7f6)
        : tone(0xff101112, 0xfff5f2e9);
    final muted = custom == null
        ? tone(0xff48616a, 0xffa7bfc3)
        : tone(0xff535452, 0xffc7c6c1);
    final action = custom == null
        ? accent ?? tone(0xff00695f, 0xff55e1c3)
        : accent != null &&
              _contrast(accent, base) >= 4.5 &&
              _contrast(accent, card) >= 4.5
        ? accent
        : tone(0xff101112, 0xffffda1a);
    final onAction = night ? base : Colors.white;
    final fill =
        button ??
        (custom == null
            ? tone(0xffb04416, 0xffff9456)
            : const Color(0xffffda1a));
    const black = Color(0xff101112);
    final label = custom == null
        ? onAction
        : foreground != null && _contrast(foreground, fill) >= 4.5
        ? foreground
        : _contrast(black, fill) >= 4.5
        ? black
        : _contrast(Colors.white, fill) >= 4.5
        ? Colors.white
        : Colors.black;
    final buttonShape = custom == null
        ? CopperFinish.buttonShape
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(custom.radius),
          );
    final scheme =
        ColorScheme.fromSeed(
          seedColor: action,
          brightness: brightness,
        ).copyWith(
          primary: base,
          onPrimary: ink,
          primaryContainer: card,
          onPrimaryContainer: muted,
          secondary: action,
          secondaryFixed: fill,
          onSecondaryFixed: label,
          onSecondary: onAction,
          secondaryContainer: Color.alphaBlend(
            action.withValues(alpha: .12),
            card,
          ),
          onSecondaryContainer: action,
          tertiary: custom == null ? tone(0xffa45108, 0xffffc071) : action,

          surface: custom == null
              ? tone(0xffe0ebea, 0xff060f15)
              : tone(0xffe9e5d9, 0xff18191a),
          surfaceContainerLowest: custom == null ? null : base,
          surfaceContainerLow: custom == null ? null : card,
          surfaceContainerHigh: custom == null ? null : card,
          surfaceContainerHighest: custom == null
              ? null
              : Color.alphaBlend(ink.withValues(alpha: .09), card),
          surfaceTint: custom == null ? null : Colors.transparent,
          surfaceContainer: card,
          onSurface: ink,
          onSurfaceVariant: custom == null
              ? tone(0xff364f58, 0xffc8dedd)
              : muted,
          outline: muted,
          outlineVariant: custom == null
              ? tone(0xff9db4b7, 0xff496572)
              : tone(0xff99978f, 0xff686966),
          error: tone(0xffbc3049, 0xffff899a),
        );
    final typography = TextTheme(
      titleLarge: TextStyle(
        fontFamily: roadbook ? 'Oswald' : null,
        fontWeight: roadbook ? FontWeight.w700 : FontWeight.w800,
        fontSize: 28,
        letterSpacing: roadbook ? 0 : -.8,
      ),
      titleMedium: TextStyle(
        fontFamily: roadbook ? 'Oswald' : null,
        fontWeight: FontWeight.w700,
        fontSize: 18,
        letterSpacing: roadbook ? 0 : -.4,
      ),
      titleSmall: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
    );
    final buttonStyle =
        ElevatedButton.styleFrom(
          minimumSize: const Size(48, 48),
          backgroundColor: scheme.copper,
          foregroundColor: scheme.onCopper,
          shape: buttonShape,
          side:
              custom != null &&
                  (_contrast(fill, base) < 3 || _contrast(fill, card) < 3)
              ? BorderSide(color: ink)
              : null,
          disabledBackgroundColor: Color.alphaBlend(
            muted.withValues(alpha: .13),
            card,
          ),
          disabledForegroundColor: muted,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          surfaceTintColor: Colors.transparent,
          shadowColor: custom == null
              ? scheme.copper.withValues(alpha: night ? .62 : .54)
              : Colors.transparent,
          animationDuration: const Duration(milliseconds: 140),
          backgroundBuilder: custom != null
              ? null
              : (_, states, child) => states.contains(WidgetState.disabled)
                    ? child!
                    : CopperFinish(child: child),
          textStyle: typography.titleSmall?.copyWith(fontFamily: 'Inter'),
        ).copyWith(
          elevation: WidgetStateProperty.resolveWith((states) {
            if (custom != null || states.contains(WidgetState.disabled)) {
              return 0;
            }
            if (states.contains(WidgetState.pressed)) return 1;
            if (states.contains(WidgetState.focused) ||
                states.contains(WidgetState.hovered)) {
              return 6;
            }
            return 4;
          }),
        );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      colorScheme: scheme,
      scaffoldBackgroundColor: base,
      cardColor: card,
      textTheme: typography,
      iconTheme: IconThemeData(color: ink),
      appBarTheme: AppBarTheme(
        backgroundColor: base,
        foregroundColor: ink,
        titleTextStyle: typography.titleMedium?.copyWith(
          color: ink,
          fontFamily: roadbook ? 'Oswald' : 'Inter',
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: action),
      inputDecorationTheme: InputDecorationTheme(
        border: custom == null
            ? null
            : OutlineInputBorder(
                borderRadius: BorderRadius.circular(custom.radius),
              ),
        focusedBorder: custom == null
            ? null
            : OutlineInputBorder(
                borderRadius: BorderRadius.circular(custom.radius),
                borderSide: BorderSide(color: action, width: 2),
              ),
        focusColor: action,
        floatingLabelStyle: TextStyle(color: ink),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: scheme.secondaryContainer,
        secondarySelectedColor: scheme.secondaryContainer,
        checkmarkColor: action,
        iconTheme: IconThemeData(color: action, size: 18),
        shape: custom == null ? const StadiumBorder() : buttonShape,
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? action.withValues(alpha: .56)
                : scheme.outlineVariant.withValues(alpha: .55),
          ),
        ),
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: action,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? action : null,
        ),
        checkColor: WidgetStatePropertyAll(onAction),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: action,
          side: BorderSide(color: action.withValues(alpha: .32)),
          shape: buttonShape,
          minimumSize: const Size(48, 48),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        shape: custom == null ? null : buttonShape,
        backgroundColor: scheme.copper,
        foregroundColor: scheme.onCopper,
        extendedTextStyle: typography.titleSmall?.copyWith(
          color: scheme.onCopper,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: action),
      ),
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: action.withValues(alpha: .25),
        cursorColor: action,
        selectionHandleColor: action,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? onAction : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? action : card,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : muted,
        ),
      ),
    );
  }
}
