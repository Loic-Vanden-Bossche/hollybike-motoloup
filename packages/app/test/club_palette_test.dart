import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'club_presets.dart';

void main() {
  test('Un ancien cache avec une seule variante conserve le club', () {
    const club = Association(
      id: 5,
      name: 'Les cols',
      status: 'Enabled',
      day: {'accent': '#421e64'},
    );
    final theme = HollyTheme.forClub(Brightness.dark, club);
    final c = theme.colorScheme;
    expect(c.isClub, isTrue);
    expect(
      contrast(c.secondary, c.primaryContainer),
      greaterThanOrEqualTo(4.5),
    );
    expect(theme.sliderTheme.activeTrackColor, c.secondary);
    expect(theme.sliderTheme.thumbColor, c.secondary);
    expect(
      theme.inputDecorationTheme.focusedBorder?.borderSide.color,
      c.secondary,
    );
  });

  test('Le mode du club résiste aux copies et transitions de Material', () {
    const colors = {'accent': '#ae4488', 'action': '#fead47'};
    final a = HollyTheme.club(Brightness.light, colors);
    final b = HollyTheme.club(Brightness.dark, colors);
    for (final t in [0.0, .35, .50, .85, 1.0]) {
      expect(ThemeData.lerp(a, b, t).colorScheme.copyWith().isClub, isTrue);
      expect(
        ThemeData.lerp(HollyTheme.light, HollyTheme.dark, t).colorScheme.isClub,
        isFalse,
      );
    }
    expect(
      HollyTheme.club(Brightness.dark, {'accent': 'bad'}),
      same(HollyTheme.dark),
    );
  });

  for (final mode in Brightness.values) {
    final night = mode == Brightness.dark;
    test('Virage reste le thème standard en mode ${mode.name}', () {
      final original = night ? HollyTheme.dark : HollyTheme.light;
      expect(HollyTheme.forClub(mode, null), same(original));
      expect(HollyTheme.club(mode, const {}), same(original));
      final c = original.colorScheme;
      expect(c.isClub, isFalse);
      expect(c.primary, Color(night ? 0xff0a151c : 0xffeff5f4));
      expect(c.primaryContainer, Color(night ? 0xff13252e : 0xffffffff));
      expect(c.onPrimary, Color(night ? 0xffecf7f6 : 0xff132e36));
      expect(c.onPrimaryContainer, Color(night ? 0xffa7bfc3 : 0xff48616a));
      expect(c.secondary, Color(night ? 0xff55e1c3 : 0xff00695f));
      expect(c.copper, Color(night ? 0xffff9456 : 0xffb04416));
    });

    test(
      'Les sept palettes gardent la même hiérarchie en mode ${mode.name}',
      () {
        for (final name in clubPresets.keys) {
          final theme = HollyTheme.forClub(mode, presetClub(name));
          final c = theme.colorScheme;
          final panel = c.primaryContainer;
          expect(
            c.primary.computeLuminance(),
            night ? inInclusiveRange(.007, .008) : inInclusiveRange(.88, .90),
            reason: name,
          );
          expect(
            contrast(panel, c.primary),
            night ? inInclusiveRange(1.14, 1.19) : inInclusiveRange(1.08, 1.12),
            reason: name,
          );
          expect(contrast(c.onPrimaryContainer, panel), inInclusiveRange(7, 9));
          final accent = HSLColor.fromColor(c.secondary);
          final caption = HSLColor.fromColor(c.onPrimaryContainer);
          expect(
            accent.saturation - caption.saturation,
            greaterThan(.35),
            reason: '$name · accent et texte secondaire',
          );
          expect(
            contrast(c.secondary, c.onPrimary),
            greaterThan(1.8),
            reason: '$name · accent et texte principal',
          );
          final outline = theme.outlinedButtonTheme.style!;
          for (final (ink, background) in [
            for (final fill in [c.secondary, c.copper]) ...[
              (fill, Color.lerp(panel, fill, .12)!),
              (fill, c.surface),
              (c.onSecondary, fill),
            ],
            (c.onSecondaryContainer, c.secondaryContainer),
            (c.onTertiaryContainer, c.tertiaryContainer),
            (
              outline.foregroundColor!.resolve({})!,
              Color.alphaBlend(outline.backgroundColor!.resolve({})!, panel),
            ),
          ]) {
            expect(
              contrast(ink, background),
              greaterThanOrEqualTo(4.5),
              reason: '$name ${mode.name} · $ink / $background',
            );
          }
        }
      },
    );

    test('Un gris quasi neutre reste discret en mode ${mode.name}', () {
      final theme = HollyTheme.forClub(
        mode,
        Association.fromJsonObject({
          'id': 42,
          'name': 'Argent',
          'status': 'Enabled',
          'brand': {'style': 'roadbook', 'accent': '#a8a7a7'},
        }),
      );
      for (final color in [
        theme.colorScheme.primary,
        theme.colorScheme.secondary,
      ]) {
        expect(HSLColor.fromColor(color).saturation, lessThan(.15));
      }
    });

    test('Deux couleurs proches restent distinctes en mode ${mode.name}', () {
      for (final (first, second) in [
        ('#556677', '#566778'),
        if (night) ...[
          ('#eeffff', '#f0ffff'),
          ('#aaaaaa', '#9b9b9b'),
        ] else ...[
          ('#000011', '#00000f'),
          ('#5f6974', '#5e6872'),
          ('#116644', '#566d46'),
        ],
      ]) {
        final c = HollyTheme.club(mode, {
          'accent': first,
          'action': second,
        }).colorScheme;
        expect(
          contrast(c.secondary, c.copper),
          greaterThan(1.20),
          reason: first,
        );
        for (final color in [c.secondary, c.copper]) {
          expect(
            contrast(color, c.primaryContainer),
            greaterThanOrEqualTo(4.5),
          );
          expect(contrast(color, c.onSecondary), greaterThanOrEqualTo(4.5));
        }
      }
    });

    test(
      'Chrome décline le bleu acier comme le studio en mode ${mode.name}',
      () {
        final scheme = HollyTheme.club(
          mode,
          night
              ? {'accent': '#939ca7', 'action': '#939aa5'}
              : {'accent': '#445467', 'action': '#535f70'},
        ).colorScheme;
        expect(scheme.primary.toARGB32(), night ? 0xff0d1620 : 0xffedf2f8);
        expect(scheme.secondary.toARGB32(), night ? 0xff66a9fa : 0xff1f62b2);
        expect(scheme.copper.toARGB32(), night ? 0xffabc7f4 : 0xff103d7e);
      },
    );

    test('Une couleur suffit pour toute la palette en mode ${mode.name}', () {
      final original = night
          ? HollyTheme.dark.colorScheme
          : HollyTheme.light.colorScheme;
      for (final input in [
        {'accent': '#000000'},
        {'action': '#ffffff'},
        {'accent': '#f5f50f'},
        {'action': '#0000ff'},
        {'accent': '#939ca7', 'action': '#939aa5'},
        {'accent': '#00ff88', 'action': '#0000ff'},
        {'accent': '#ee2266', 'action': '#33ffee'},
        {'accent': 'oops', 'action': '#1144aa'},
      ]) {
        final c = HollyTheme.club(mode, input).colorScheme;
        expect(c.isClub, isTrue);
        for (final color in [
          c.primary,
          c.surface,
          c.primaryContainer,
          c.tertiary,
          c.secondary,
          c.copper,
          c.scheduled,
          c.gallery,
          c.error,
        ]) {
          expect([
            original.secondary,
            original.tertiary,
            original.copper,
            original.primary,
            original.surface,
          ], isNot(contains(color)));
        }
        for (final (ink, base) in [
          for (final base in [c.primary, c.primaryContainer, c.surface]) ...[
            (c.onPrimary, base),
            (c.onPrimaryContainer, base),
            (c.secondary, base),
            (c.copper, base),
          ],
          (c.onSecondary, c.secondary),
          (c.onCopper, c.copper),
          (c.onSecondaryContainer, c.secondaryContainer),
          (c.onTertiaryContainer, c.tertiaryContainer),
          (c.onError, c.error),
        ]) {
          expect(
            contrast(ink, base),
            greaterThanOrEqualTo(4.5),
            reason: '$input: $ink on $base',
          );
        }
      }
    });
  }
}
