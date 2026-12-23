/// These categories only affect speech. Selecting one never enables a data
/// source, shares a location, or suppresses an alert on the map.
enum GuideSound { danger, traffic, weather, group, fuel, stop }

/// Keep units explicit for offline speech engines, especially over Bluetooth.
String spokenDistance(int meters) {
  if (meters < 1000) return '$meters mètres';
  final hundreds = (meters / 100).round();
  final km = hundreds ~/ 10;
  final rest = hundreds % 10 * 100;
  final whole = '$km kilomètre${km > 1 ? 's' : ''}';
  return rest == 0 ? whole : '$whole et $rest mètres';
}

final class GuideOptions {
  final bool background, keepAwake, discreet, alertsOnly;
  final Set<GuideSound> _muted;

  const GuideOptions({
    this.background = true,
    this.keepAwake = true,
    this.discreet = true,
    this.alertsOnly = false,
  }) : _muted = const {};

  GuideOptions._(
    this.background,
    this.keepAwake,
    this.discreet,
    this.alertsOnly,
    this._muted,
  );

  bool allows(GuideSound category) => !_muted.contains(category);

  GuideOptions copyWith({
    bool? background,
    bool? keepAwake,
    bool? discreet,
    bool? alertsOnly,
  }) => GuideOptions._(
    background ?? this.background,
    keepAwake ?? this.keepAwake,
    discreet ?? this.discreet,
    alertsOnly ?? this.alertsOnly,
    _muted,
  );

  GuideOptions withSound(GuideSound category, bool enabled) => GuideOptions._(
    background,
    keepAwake,
    discreet,
    alertsOnly,
    {..._muted.where((sound) => sound != category), if (!enabled) category},
  );

  Map<String, dynamic> toJson() => {
    'background': background,
    'keepAwake': keepAwake,
    'discreet': discreet,
    'alertsOnly': alertsOnly,
    'muted': [
      for (final sound in GuideSound.values)
        if (!allows(sound)) sound.name,
    ],
  };

  factory GuideOptions.read(Map data) {
    final muted = data['muted'];
    return GuideOptions._(
      data['background'] != false,
      data['keepAwake'] != false,
      data['discreet'] != false,
      data['alertsOnly'] == true,
      {
        if (muted is List)
          for (final sound in GuideSound.values)
            if (muted.contains(sound.name)) sound,
      },
    );
  }
}
