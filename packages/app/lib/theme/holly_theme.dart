import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/theme/club_finish.dart';
import 'package:hollybike/theme/club_palette.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:material_ui/material_ui.dart';

export 'club_palette.dart' show ClubColors, ClubIllustration;

/// Secondary is the selection color. Its fixed pair is reserved for primary actions.
extension RideColors on ColorScheme {
  Color get scheduled => isClub
      ? Color.lerp(copper, onPrimary, .28)!
      : HollyTheme.scheduled(brightness);
  Color get gallery => isClub ? copper : HollyTheme.gallery(brightness);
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
    this.pressed = false,
    required this.child,
  });
  final ShapeBorder shape;
  final Widget? child;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final finish = Theme.of(context).extension<ClubFinish>();
    if (finish != null) {
      return ClubButtonSurface(
        finish: finish,
        shape: shape,
        pressed: pressed,
        child: child,
      );
    }
    final c = Theme.of(context).colorScheme;
    if (c.isClub) {
      return DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              c.onPrimary.withValues(alpha: .13),
              c.onPrimary.withValues(alpha: 0),
            ],
          ),
        ),
        child: child,
      );
    }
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

  static ThemeData forClub(Brightness brightness, Association? association) {
    final night = brightness == Brightness.dark;
    final preferred = night ? association?.night : association?.day;
    // A cached profile can predate the second variant. Recheck contrast for
    // the requested mode even when we only have the opposite seeds.
    return club(
      brightness,
      preferred?.isNotEmpty == true
          ? preferred
          : night
          ? association?.day
          : association?.night,
      finish: association != null && association.hasEffect
          ? ClubFinish(association.effect, association.effectIntensity / 100)
          : null,
    );
  }

  static ThemeData club(
    Brightness brightness,
    Map<String, String>? colors, {
    ClubFinish? finish,
  }) {
    Color? read(String key) {
      final hex = colors?[key];
      if (hex == null || !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(hex)) {
        return null;
      }
      return Color(0xff000000 | int.parse(hex.substring(1), radix: 16));
    }

    final accent = read('accent'), action = read('action');
    if (accent == null && action == null && finish == null) {
      return brightness == Brightness.light ? light : dark;
    }
    return _build(brightness, accent: accent, button: action, finish: finish);
  }

  static ColorScheme _virage(Brightness brightness) {
    final night = brightness == Brightness.dark;
    Color tone(int day, int dark) => Color(night ? dark : day);
    final base = tone(0xffeff5f4, 0xff0a151c);
    final card = tone(0xffffffff, 0xff13252e);
    final ink = tone(0xff132e36, 0xffecf7f6);
    final muted = tone(0xff48616a, 0xffa7bfc3);
    final action = tone(0xff00695f, 0xff55e1c3);
    final onAction = night ? base : Colors.white;
    return ColorScheme.fromSeed(
      seedColor: action,
      brightness: brightness,
    ).copyWith(
      primary: base,
      onPrimary: ink,
      primaryContainer: card,
      onPrimaryContainer: muted,
      secondary: action,
      secondaryFixed: tone(0xffb04416, 0xffff9456),
      onSecondaryFixed: onAction,
      onSecondary: onAction,
      secondaryContainer: Color.alphaBlend(action.withValues(alpha: .12), card),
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
  }

  static ThemeData _build(
    Brightness brightness, {
    Color? accent,
    Color? button,
    ClubFinish? finish,
  }) {
    final night = brightness == Brightness.dark;
    final seed = accent ?? button;
    final custom = seed != null;
    final scheme = custom
        ? clubPalette(brightness, seed, button ?? seed)
        : _virage(brightness);
    final base = scheme.primary;
    final card = scheme.primaryContainer;
    final ink = scheme.onPrimary;
    final muted = scheme.onPrimaryContainer;
    final action = scheme.secondary;
    final onAction = scheme.onSecondary;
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
          shadowColor: finish != null
              ? Colors.transparent
              : scheme.copper.withValues(alpha: night ? .62 : .54),
          animationDuration: const Duration(milliseconds: 140),
          backgroundBuilder: (_, states, child) =>
              states.contains(WidgetState.disabled)
              ? child!
              : CopperFinish(
                  pressed: states.contains(WidgetState.pressed),
                  child: child,
                ),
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
      extensions: finish == null ? null : [finish],
      fontFamily: 'Inter',
      colorScheme: scheme,
      scaffoldBackgroundColor: base,
      dividerColor: custom
          ? scheme.outlineVariant.withValues(alpha: .55)
          : null,
      disabledColor: custom ? muted : null,
      // The Material fallback uses primary for an open section. In Virage
      // primary is the page background, which can hide the active chevron.
      expansionTileTheme: ExpansionTileThemeData(
        collapsedTextColor: ink,
        collapsedIconColor: muted,
        textColor: action,
        iconColor: action,
        shape: const Border(),
        collapsedShape: const Border(),
      ),
      listTileTheme: custom
          ? ListTileThemeData(
              iconColor: action,
              selectedColor: scheme.onSecondaryContainer,
              selectedTileColor: scheme.secondaryContainer,
            )
          : null,
      segmentedButtonTheme: custom
          ? SegmentedButtonThemeData(
              style: SegmentedButton.styleFrom(
                foregroundColor: ink,
                backgroundColor: card,
                selectedForegroundColor: onAction,
                selectedBackgroundColor: action,
                side: BorderSide(color: scheme.outlineVariant),
              ),
            )
          : null,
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
      sliderTheme: SliderThemeData(
        activeTrackColor: action,
        inactiveTrackColor: scheme.outlineVariant,
        thumbColor: action,
        overlayColor: action.withValues(alpha: .15),
        valueIndicatorColor: action,
        valueIndicatorTextStyle: TextStyle(
          color: onAction,
          fontFamily: 'Inter',
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: action),
      inputDecorationTheme: glassInputTheme(scheme),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: muted.withValues(alpha: .6),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: ink.withValues(alpha: .12)),
        ),
      ),
      chipTheme: ChipThemeData(
        color: custom
            ? WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) return action;
                if (states.contains(WidgetState.disabled)) {
                  return scheme.surface;
                }
                return card;
              })
            : null,
        backgroundColor: card,
        selectedColor: scheme.secondaryContainer,
        secondarySelectedColor: scheme.secondaryContainer,
        checkmarkColor: custom ? onAction : action,
        iconTheme: IconThemeData(color: custom ? null : action, size: 18),
        shape: const StadiumBorder(),
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? action.withValues(alpha: .56)
                : custom
                ? scheme.outlineVariant
                : scheme.outlineVariant.withValues(alpha: .55),
          ),
        ),
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: custom
              ? WidgetStateColor.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) return onAction;
                  if (states.contains(WidgetState.disabled)) return muted;
                  return ink;
                })
              : ink,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: custom ? onAction : action,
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
          backgroundColor: custom
              ? action.withValues(alpha: night ? .075 : .045)
              : null,
          side: BorderSide(color: action.withValues(alpha: custom ? .52 : .32)),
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
