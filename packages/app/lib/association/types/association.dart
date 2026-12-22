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
  final String? cover;
  final String? eventCover;
  final String? tagline;
  final Map<String, String> day;
  final Map<String, String> night;

  String? logo(bool dark) => dark ? darkLogo ?? picture : picture ?? darkLogo;

  const Association({
    required this.id,
    required this.name,
    required this.status,
    this.picture,
    this.darkLogo,
    this.cover,
    this.eventCover,
    this.tagline,
    this.day = const {},
    this.night = const {},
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
      cover: images?["cover"],
      eventCover: images?["eventCover"],
      tagline: brand?["tagline"],
      day: colors("day"),
      night: colors("night"),
      id: object["id"],
      name: object["name"],
      status: object["status"],
    );
  }
}
