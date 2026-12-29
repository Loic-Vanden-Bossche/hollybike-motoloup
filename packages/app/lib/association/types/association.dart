/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:ui' show Color;

/// Wire names shared with the club editor. A palette never implies an effect.
enum ClubEffect {
  none,
  chrome,
  virage,
  grenat,
  glacier,
  dune,
  lilas,
  foret,
  rallye,
}

class Association {
  final int id;
  final String name;
  final String status;
  final String? picture;
  final String? darkLogo;
  final String? compactLogo;
  final String? cover;
  final String? eventCover;
  final String? tagline;
  final Map<String, String> day;
  final Map<String, String> night;
  final ClubEffect effect;
  final int effectIntensity;
  bool get hasEffect => effect != ClubEffect.none && effectIntensity > 0;
  final int revision;
  final String membersLabel;
  final String clubLabel;
  final String meetup;

  // Keep the original HollyBike wordmark where the club hasn't supplied
  // its own compact mark or labels. Color choices never alter the layout.
  bool get hasIdentity =>
      compactLogo != null || membersLabel.isNotEmpty || clubLabel.isNotEmpty;

  String? logo(bool dark, {bool compact = false}) {
    if (compact && compactLogo != null) return compactLogo;
    return (dark ? darkLogo ?? picture : picture ?? darkLogo) ?? compactLogo;
  }

  const Association({
    required this.id,
    required this.name,
    required this.status,
    this.picture,
    this.darkLogo,
    this.compactLogo,
    this.cover,
    this.eventCover,
    this.tagline,
    this.day = const {},
    this.night = const {},
    this.effect = ClubEffect.none,
    this.effectIntensity = 100,
    this.revision = 0,
    this.membersLabel = '',
    this.clubLabel = '',
    this.meetup = '',
  });

  static Association fromJsonObject(dynamic object) {
    verifyObjectAttributeNotNull(String attribute) {
      if (object[attribute] == null) {
        throw FormatException("Missing $attribute inside server response");
      }
    }

    ["id", "name", "status"].forEach(verifyObjectAttributeNotNull);

    final brand = object["brand"] as Map?;
    final intensity = brand?['effectIntensity'];
    final images = brand?["images"] as Map?;
    Map<String, String> colors(String mode) {
      // A 2.9.1 preset included automatic colors, even in the offline cache.
      // Only carry over explicit choices, adapted for the original buttons.
      final preset = (brand?['style'] as String?)?.isNotEmpty == true;
      final palette = preset ? brand : brand?[mode] as Map?;
      final result = <String, String>{};
      for (final key in ['accent', 'action']) {
        final value = palette?[key];
        if (value is! String || value.isEmpty) continue;
        final color = preset ? _legacyTint(value, mode == 'night') : value;
        if (color != null) result[key] = color;
      }
      return result;
    }

    return Association(
      picture: object["picture"],
      darkLogo: images?["darkLogo"],
      compactLogo: images?["compactLogo"],
      cover: images?["cover"],
      eventCover: images?["eventCover"],
      tagline: brand?["tagline"],
      revision: brand?["revision"] ?? 0,
      membersLabel: brand?["membersLabel"] ?? '',
      clubLabel: brand?["clubLabel"] ?? '',
      meetup: brand?["meetup"] ?? '',
      day: colors("day"),
      night: colors("night"),
      effect: ClubEffect.values.firstWhere(
        (effect) => effect.name == brand?['effect'],
        orElse: () => ClubEffect.none,
      ),
      effectIntensity: intensity is int ? intensity.clamp(0, 100) : 100,
      id: object["id"],
      name: object["name"],
      status: object["status"],
    );
  }

  // Match the studio for older servers. Current palettes arrive precomputed.
  static String? _legacyTint(String hex, bool dark) {
    if (!RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(hex)) return null;
    final rgb = int.parse(hex.substring(1), radix: 16);
    final target = dark ? 255 : 0;
    for (var step = 0; step <= 100; step++) {
      int tint(int channel) =>
          (channel + (target - channel) * step / 100).round();
      final color = Color.fromARGB(
        255,
        tint(rgb >> 16),
        tint((rgb >> 8) & 255),
        tint(rgb & 255),
      );
      final luminance = color.computeLuminance();
      if (dark ? luminance >= .32 : luminance <= .14) {
        return '#${color.toARGB32().toRadixString(16).substring(2)}';
      }
    }
    return null;
  }
}
