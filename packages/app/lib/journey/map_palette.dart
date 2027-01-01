import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Only resolved colors cross the local map bridge. No account or club data.
typedef MapPalette = ({
  Color base,
  Color surface,
  Color ink,
  Color muted,
  Color accent,
  Color accentInk,
  Color action,
  Color actionInk,
  Color alert,
  Color alertInk,
});

MapPalette? mapPalette(ColorScheme? colors) {
  if (colors == null || !colors.isClub) return null;
  return (
    base: colors.primary,
    surface: colors.primaryContainer,
    ink: colors.onPrimary,
    muted: colors.onPrimaryContainer,
    accent: colors.secondary,
    accentInk: colors.onSecondary,
    action: colors.copper,
    actionInk: colors.onCopper,
    alert: colors.error,
    alertInk: colors.onError,
  );
}

String _hex(Color color) =>
    '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

extension MapPaletteValues on MapPalette {
  String get previewKey =>
      [base, surface, ink, accent, action].map(_hex).join();

  Map<String, String> get web => {
    'base': _hex(base),
    'surface': _hex(surface),
    'ink': _hex(ink),
    'muted': _hex(muted),
    'accent': _hex(accent),
    'accentInk': _hex(accentInk),
    'action': _hex(action),
    'actionInk': _hex(actionInk),
    'alert': _hex(alert),
    'alertInk': _hex(alertInk),
  };
}
