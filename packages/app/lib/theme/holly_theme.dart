import 'package:hollybike/association/types/association.dart';
import 'package:material_ui/material_ui.dart';

/// Secondary is the selection color. Its fixed pair is reserved for primary actions.
extension RideColors on ColorScheme {
  Color get copper => secondaryFixed;
  Color get onCopper => onSecondaryFixed;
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
      );

  static ThemeData club(Brightness brightness, Map<String, String>? colors) {
    Color? read(String key) {
      final hex = colors?[key];
      if (hex == null || !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(hex)) {
        return null;
      }
      return Color(0xff000000 | int.parse(hex.substring(1), radix: 16));
    }

    final accent = read('accent'), action = read('action');
    if (accent == null && action == null) {
      return brightness == Brightness.light ? light : dark;
    }
    return _build(brightness, accent: accent, button: action);
  }

  static ThemeData _build(
    Brightness brightness, {
    Color? accent,
    Color? button,
  }) {
    final night = brightness == Brightness.dark;
    Color tone(int day, int dark) => Color(night ? dark : day);
    final base = tone(0xffeff5f4, 0xff0a151c);
    final card = tone(0xffffffff, 0xff13252e);
    final ink = tone(0xff132e36, 0xffecf7f6);
    final muted = tone(0xff48616a, 0xffa7bfc3);
    final action = accent ?? tone(0xff00695f, 0xff55e1c3);
    final onAction = night ? base : Colors.white;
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
          secondaryFixed: button ?? tone(0xffb04416, 0xffff9456),
          onSecondaryFixed: onAction,
          onSecondary: onAction,
          secondaryContainer: Color.alphaBlend(
            action.withValues(alpha: .12),
            card,
          ),
          onSecondaryContainer: action,
          tertiary: tone(0xffa45108, 0xffffc071),

          surface: tone(0xffe0ebea, 0xff060f15),
          surfaceContainer: card,
          onSurface: ink,
          onSurfaceVariant: tone(0xff364f58, 0xffc8dedd),
          outline: muted,
          outlineVariant: tone(0xff9db4b7, 0xff496572),
          error: tone(0xffbc3049, 0xffff899a),
        );
    const typography = TextTheme(
      titleLarge: TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: 28,
        letterSpacing: -.8,
      ),
      titleMedium: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 18,
        letterSpacing: -.4,
      ),
      titleSmall: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
    );
    final buttonStyle =
        ElevatedButton.styleFrom(
          minimumSize: const Size(48, 48),
          backgroundColor: scheme.copper,
          foregroundColor: scheme.onCopper,
          shape: CopperFinish.buttonShape,
          disabledBackgroundColor: Color.alphaBlend(
            muted.withValues(alpha: .13),
            card,
          ),
          disabledForegroundColor: muted,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          surfaceTintColor: Colors.transparent,
          shadowColor: scheme.copper.withValues(alpha: night ? .62 : .54),
          animationDuration: const Duration(milliseconds: 140),
          backgroundBuilder: (_, states, child) =>
              states.contains(WidgetState.disabled)
              ? child!
              : CopperFinish(child: child),
          textStyle: typography.titleSmall?.copyWith(fontFamily: 'Inter'),
        ).copyWith(
          elevation: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return 0;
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
          fontFamily: 'Inter',
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: action),
      inputDecorationTheme: InputDecorationTheme(
        focusColor: action,
        floatingLabelStyle: TextStyle(color: ink),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: scheme.secondaryContainer,
        secondarySelectedColor: scheme.secondaryContainer,
        checkmarkColor: action,
        iconTheme: IconThemeData(color: action, size: 18),
        shape: const StadiumBorder(),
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
          shape: CopperFinish.buttonShape,
          minimumSize: const Size(48, 48),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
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
