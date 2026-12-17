import 'package:material_ui/material_ui.dart';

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

  static ThemeData _build(Brightness brightness) {
    final night = brightness == Brightness.dark;
    Color tone(int day, int dark) => Color(night ? dark : day);
    final base = tone(0xffeff5f4, 0xff0a151c);
    final card = tone(0xffffffff, 0xff13252e);
    final ink = tone(0xff132e36, 0xffecf7f6);
    final muted = tone(0xff48616a, 0xffa7bfc3);
    final action = tone(0xff00695f, 0xff55e1c3);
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
    final buttonStyle = ElevatedButton.styleFrom(
      minimumSize: const Size(48, 48),
      backgroundColor: action,
      foregroundColor: onAction,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 0,
      textStyle: typography.titleSmall?.copyWith(fontFamily: 'Inter'),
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
      elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: action,
        foregroundColor: onAction,
        extendedTextStyle: typography.titleSmall?.copyWith(color: onAction),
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
