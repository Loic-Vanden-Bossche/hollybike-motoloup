/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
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
  final int revision;
  final String style;
  final String membersLabel;
  final String clubLabel;
  final String meetup;

  bool get roadbook => style == 'roadbook';
  bool get custom => roadbook || style == 'modern';
  double get radius => roadbook ? 8 : 16;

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
    this.revision = 0,
    this.style = '',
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
    final images = brand?["images"] as Map?;
    Map<String, String> colors(String mode) =>
        Map<String, String>.from(brand?[mode] as Map? ?? const {});
    return Association(
      picture: object["picture"],
      darkLogo: images?["darkLogo"],
      compactLogo: images?["compactLogo"],
      cover: images?["cover"],
      eventCover: images?["eventCover"],
      tagline: brand?["tagline"],
      revision: brand?["revision"] ?? 0,
      style: brand?["style"] ?? '',
      membersLabel: brand?["membersLabel"] ?? '',
      clubLabel: brand?["clubLabel"] ?? '',
      meetup: brand?["meetup"] ?? '',
      day: colors("day"),
      night: colors("night"),
      id: object["id"],
      name: object["name"],
      status: object["status"],
    );
  }
}
