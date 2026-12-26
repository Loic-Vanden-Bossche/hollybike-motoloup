import 'package:flutter/services.dart';

/// The native service validates and persists each patch. Flutter keeps no
/// separate preference cache, including in the post-ride summary path.
class RideSettings {
  RideSettings._(this._values);

  static const _channel = MethodChannel('com.hollybike/ride_settings');
  final Map<String, Object?> _values;

  static Future<RideSettings> read() => _snapshot('read');

  static Future<RideSettings> save(String key, Object value) =>
      _snapshot('save', {key: value});

  static Future<RideSettings> _snapshot(
    String method, [
    Map<String, Object>? patch,
  ]) async {
    final values = await _channel.invokeMapMethod<String, Object?>(
      method,
      patch,
    );
    if (values == null) throw const FormatException('Réglages indisponibles');
    return RideSettings._(values);
  }

  static Future<bool> summaryEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('summary') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> openPromotion() async {
    try {
      return await _channel.invokeMethod<bool>('openPromotion') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  bool enabled(String key) => _values[key] == true;
  String choice(String key) => _values[key] as String;
  String get mode => choice('mode');
  List<String> get metrics => List<String>.from(_values['metrics'] as List);
  bool get supportsLive => enabled('supportsLive');
  bool get usesLive => mode == 'auto' || mode == 'live';
  bool get usesCockpit => mode == 'auto' || mode == 'cockpit';

  // Android IMPORTANCE_NONE = 0, MIN = 1. Neither supports promotion.
  int _importance(String key) => _values[key] as int;
  bool eligible(String key) =>
      enabled('notifications') && enabled('canPromote') && _importance(key) > 1;

  bool cockpit(String key) =>
      mode == 'cockpit' ||
      (mode == 'auto' && (!enabled('promote') || !eligible(key)));

  bool chip(String key) =>
      usesLive && enabled('promote') && eligible(key) && enabled('lockDetails');

  String get liveStatus {
    if (!supportsLive) return 'Non pris en charge sur cet appareil';
    if (!enabled('notifications') || !enabled('canPromote')) {
      return 'Désactivé dans les réglages Android';
    }
    if (eligible('tracking') && eligible('guidance')) return 'Disponible';
    if (eligible('tracking')) return 'Disponible pour le suivi GPS uniquement';
    if (eligible('guidance')) return 'Disponible pour le guidage uniquement';
    return 'Indisponible avec les canaux actuels';
  }

  List<(String, String?)> get warnings {
    if (!enabled('notifications')) {
      return [('Notifications désactivées sur ce téléphone', null)];
    }
    return [
      for (final (key, channel, label) in [
        ('tracking', 'tracking_channel', 'Suivi GPS'),
        ('guidance', 'ride_guidance', 'Guidage moto'),
        if (enabled('summary')) ('recap', 'rides_recap', 'Bilan'),
      ])
        if (_importance(key) == 0)
          ('$label · Canal désactivé', channel)
        else if (_importance(key) == 1 &&
            key != 'recap' &&
            usesLive &&
            enabled('promote') &&
            supportsLive)
          ('$label · Importance trop faible pour Live Updates', channel),
    ];
  }
}
