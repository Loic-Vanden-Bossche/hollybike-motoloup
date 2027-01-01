import 'dart:ui' show Color;

import 'package:hollybike/association/types/association.dart';

// As in the studio (club_effects.js). Decode the original seeds so we exercise
// both day/night variants without duplicating their derived colors.
const clubPresets = {
  'grenat': ('#8d4558', '#aa6046'),
  'glacier': ('#449de4', '#70ddce'),
  'dune': ('#e1aa63', '#e7784c'),
  'lilas': ('#ab82fa', '#fa789c'),
  'foret': ('#70bc70', '#c7d96b'),
  'rallye': ('#ed5267', '#efaa26'),
  'chrome': ('#445467', '#535f70'),
};

Association presetClub(String name) {
  final (accent, action) = clubPresets[name]!;
  return Association.fromJsonObject({
    'id': 8,
    'name': 'Les cols du lac',
    'status': 'Enabled',
    'brand': {
      'style': 'roadbook',
      'accent': accent,
      'action': action,
      'effect': name,
    },
  });
}

double contrast(Color ink, Color surface) {
  final a = ink.computeLuminance() + .05, b = surface.computeLuminance() + .05;
  return a > b ? a / b : b / a;
}
