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
  final bool background, keepAwake, discreet, alertsOnly, autoMap;
  final bool cycleSport, vibrate;
  final Set<GuideSound> _muted;

  const GuideOptions({
    this.background = true,
    this.keepAwake = true,
    this.discreet = true,
    this.alertsOnly = false,
    this.autoMap = true,
    this.cycleSport = false,
    this.vibrate = false,
  }) : _muted = const {};

  GuideOptions._(
    this.background,
    this.keepAwake,
    this.discreet,
    this.alertsOnly,
    this.autoMap,
    this.cycleSport,
    this.vibrate,
    this._muted,
  );

  bool allows(GuideSound category) => !_muted.contains(category);

  GuideOptions copyWith({
    bool? background,
    bool? keepAwake,
    bool? discreet,
    bool? alertsOnly,
    bool? autoMap,
    bool? cycleSport,
    bool? vibrate,
  }) => GuideOptions._(
    background ?? this.background,
    keepAwake ?? this.keepAwake,
    discreet ?? this.discreet,
    alertsOnly ?? this.alertsOnly,
    autoMap ?? this.autoMap,
    cycleSport ?? this.cycleSport,
    vibrate ?? this.vibrate,
    _muted,
  );

  GuideOptions withSound(GuideSound category, bool enabled) => GuideOptions._(
    background,
    keepAwake,
    discreet,
    alertsOnly,
    autoMap,
    cycleSport,
    vibrate,
    {..._muted.where((sound) => sound != category), if (!enabled) category},
  );

  Map<String, dynamic> toJson() => {
    'background': background,
    'keepAwake': keepAwake,
    'discreet': discreet,
    'alertsOnly': alertsOnly,
    'autoMap': autoMap,
    if (cycleSport) 'cycleSport': true,
    if (vibrate) 'vibrate': true,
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
      data['autoMap'] == null || data['autoMap'] == true,
      data['cycleSport'] == true,
      data['vibrate'] == true,
      {
        if (muted is List)
          for (final sound in GuideSound.values)
            if (muted.contains(sound.name)) sound,
      },
    );
  }
}
