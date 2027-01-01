import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/event/group/ride_group.dart' show StopCheck;
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/notification/permission.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart' show RideIconTile;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart'
    show PermissionStatus;

import 'library.dart';
import 'rescue_space.dart';

typedef PowerSample = Map<String, dynamic>;

/// Range at the current charge, using the device's measured discharge. A single
/// percentage step may represent anything from a few seconds to a long interval.
({int low, int high})? measuredMinutes(PowerSample a, PowerSample b) {
  final start = a['percent'] as num?, end = b['percent'] as num?;
  if (start == null ||
      end == null ||
      start <= 0 ||
      start > 100 ||
      a['elapsed'] is! int ||
      b['elapsed'] is! int ||
      end <= 0 ||
      end > start ||
      a['busy'] == true ||
      b['busy'] == true ||
      a['plugged'] != false ||
      b['plugged'] != false) {
    return null;
  }
  final minutes = (b['elapsed'] - a['elapsed']) / 60000;
  if (minutes < 5 || minutes > 60) return null;
  final first = a['charge'] as int?, last = b['charge'] as int?;
  final num drop;
  if (first != null && last != null && first > last && last > 0) {
    drop = (first - last) * start / first;
    if (drop < .4 || (drop - (start - end)).abs() > 2) return null;
  } else {
    drop = start - end;
    if (drop < 2) return null;
  }
  final estimate = end * minutes / drop;
  return (low: (estimate * .7).floor(), high: (estimate * 1.25).ceil());
}

/// Only the last fix is held in memory. Credit intervals bounded by two
/// fresh, stationary readings while the screen was off.
class PhoneTrialGps {
  PhoneTrialGps(this.started);
  final int started;
  final _stop = StopCheck(threshold: .4);
  Position? _last;
  bool _dark = false;
  int _darkMs = 0, fixes = 0;
  bool get moving => _stop.moving;

  bool lost(int now) =>
      now - (_last?.timestamp.millisecondsSinceEpoch ?? started) > 15000;

  void accept(Position fix, {required int now, required bool dark}) {
    final at = fix.timestamp.millisecondsSinceEpoch;
    final previous = _last;
    final last = previous?.timestamp.millisecondsSinceEpoch;
    if (at < started ||
        at > now + 2000 ||
        now - at > 6000 ||
        (last != null && at <= last) ||
        !fix.speed.isFinite ||
        fix.speed < 0 ||
        !fix.accuracy.isFinite ||
        fix.accuracy < 0 ||
        fix.accuracy > 40 ||
        !(fix.latitude.abs() <= 90 && fix.longitude.abs() <= 180)) {
      return;
    }
    _stop.accept(
      now: now,
      time: at,
      speed: fix.speed,
      accuracy: fix.accuracy,
      distance: previous == null
          ? 0
          : Geolocator.distanceBetween(
              previous.latitude,
              previous.longitude,
              fix.latitude,
              fix.longitude,
            ),
    );
    _last = fix;
    if (dark && _stop.stopped(now)) {
      fixes++;
      if (_dark && last != null) _darkMs += at - last;
    }
    _dark = dark;
  }

  bool covered(int now, int elapsed) =>
      _stop.stopped(now) && fixes >= 30 && _darkMs >= elapsed * .75;
}

class DeviceTrial extends StatefulWidget {
  final OfflineLibrary library;
  final int? event;
  const DeviceTrial({super.key, required this.library, this.event});

  @override
  State<DeviceTrial> createState() => _DeviceTrialState();
}

class _DeviceTrialState extends State<DeviceTrial> {
  static const voice = MethodChannel('com.hollybike/guidance');
  final _scroll = ScrollController();
  StreamSubscription<Position>? _gps;
  PowerSample? _start;
  Timer? _timer;
  bool _busy = false, _dark = false, _heard = false;
  late PhoneTrialGps _signal;
  int _minutes = 0, _generation = 0;
  int get _now => DateTime.now().millisecondsSinceEpoch;
  bool _current(int version) => mounted && version == _generation;
  static const _gpsLost =
      'Essai interrompu. Le GPS ne fournit plus de positions récentes et précises.';
  static const _occupied =
      'Terminez le guidage ou le suivi en cours avant cet essai.';
  String? _result, _message;
  bool _issue = false, _restoring = true;
  int? _bytes;
  File get _file => File('${widget.library.root.path}/phone-trial');

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    _bytes = await rescueFreeBytes();
    await widget.library.initialized;
    if (!mounted || widget.library.closed) return;
    try {
      final last = jsonDecode(await _file.readAsString());
      if (last['summary'] is String) _result = last['summary'];
    } catch (_) {
      // The first trial has no estimate.
    }
    if (mounted) setState(() => _restoring = false);
  }

  Future<PowerSample> _sample() async =>
      await rescueDevice.invokeMapMethod<String, dynamic>('sample') ?? {};

  Future<void> _begin() async {
    if (_busy ||
        !await confirmGroupStop(context, 'Tester le mode économe') ||
        !mounted) {
      return;
    }
    final library = widget.library;
    if (library.closed || !library.ready) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final generation = ++_generation;
    try {
      if (library.active != null || await library.live()) {
        return _end(_occupied);
      }
      if (!await Geolocator.isLocationServiceEnabled() ||
          !const {
            LocationPermission.always,
            LocationPermission.whileInUse,
          }.contains(await Geolocator.checkPermission())) {
        return _end(
          'Autorisez la localisation et activez le GPS. Sans eux, le suivi écran éteint ne pourra pas être vérifié.',
        );
      }
      if (!_current(generation) || library.closed) return;
      if (await NotificationAccess.request() != PermissionStatus.granted) {
        return _end(
          'Autorisez les notifications pour suivre l’essai du GPS écran éteint. La mesure n’a pas démarré.',
        );
      }
      final check = await _sample();
      if (!_current(generation) || library.closed) return;
      if (check['busy'] != false || library.active != null) {
        return _end(_occupied);
      }
      if (await voice.invokeMethod<bool>('prepare') != true) {
        return _end(
          'Voix française indisponible. Vérifiez la synthèse vocale du téléphone.',
        );
      }
      final first = await _sample();
      if (!_current(generation) || library.closed) return;
      if (first['busy'] != false || library.active != null) {
        return _end(_occupied);
      }
      if (first['plugged'] != false || first['percent'] == null) {
        return _end(
          'Débranchez le téléphone et vérifiez que le niveau de batterie est disponible.',
        );
      }
      _signal = PhoneTrialGps(_now);
      _minutes = 0;
      _dark = false;
      _heard = false;
      _start = first;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _gps =
          Geolocator.getPositionStream(
            locationSettings: AndroidSettings(
              forceLocationManager: true,
              accuracy: LocationAccuracy.best,
              distanceFilter: 0,
              intervalDuration: const Duration(seconds: 2),
              foregroundNotificationConfig: const ForegroundNotificationConfig(
                notificationTitle: 'Essai d’autonomie HollyBike',
                notificationText: 'GPS local, sans enregistrement ni partage',
                enableWakeLock: true,
              ),
            ),
          ).listen(
            (fix) {
              if (!_current(generation)) return;
              final now = _now;
              if (_signal.lost(now)) return _end(_gpsLost);
              _signal.accept(fix, now: now, dark: _dark);
              if (_signal.moving) {
                _end('Essai interrompu pendant le déplacement.');
              }
            },
            onDone: () {
              if (_current(generation)) _end(_gpsLost);
            },
            onError: (_) {
              if (_current(generation)) {
                _end(
                  'Suivi impossible. Vérifiez les autorisations de localisation et de notification.',
                );
              }
            },
          );
      _timer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _measure(generation),
      );
      final spoken = await voice.invokeMethod<Object>(
        'speak',
        'Essai du mode économe. Éteignez l’écran et restez à l’arrêt.',
      );
      if (_current(generation) && spoken != true) {
        _end('Voix indisponible. Réessayez quand la sortie audio est libre.');
      }
    } catch (_) {
      _end(
        'Essai indisponible sur cet appareil. Vérifiez les autorisations et la voix.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _measure(int version) async {
    final first = _start;
    if (first == null || !mounted || version != _generation) return;
    try {
      final now = await _sample();
      if (!_current(version)) return;
      if (now['busy'] != false || widget.library.active != null) {
        return _end(_occupied);
      }
      if (_signal.lost(_now)) return _end(_gpsLost);
      if (widget.library.closed || now['plugged'] != false) {
        return _end('Essai interrompu.');
      }
      _minutes = ((now['elapsed'] - first['elapsed']) / 60000).floor();
      _dark = now['dark'] == true;
      if (_minutes >= 60) {
        return _end('Essai terminé. Relancez une mesure plus courte.');
      }
      if (_dark && !_heard) {
        final spoken = await voice.invokeMethod<Object>(
          'speak',
          'La voix reste active, écran éteint.',
        );
        if (!_current(version)) return;
        _heard = spoken == true;
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (_current(version)) {
        _end('Le téléphone ne fournit plus de mesure.');
      }
    }
  }

  Future<void> _finish() async {
    final first = _start;
    if (first == null || _busy) return;
    setState(() => _busy = true);
    try {
      final now = await _sample();
      if (!mounted || _start != first || widget.library.closed) return;
      if (now['busy'] != false || widget.library.active != null) {
        return _end(_occupied);
      }
      final range = measuredMinutes(first, now);
      if (range == null ||
          !_heard ||
          !_signal.covered(_now, now['elapsed'] - first['elapsed'])) {
        return _end(
          'Mesure insuffisante. Réessayez plus longtemps, téléphone débranché, écran éteint et GPS actif.',
        );
      }
      final at = DateFormat('dd/MM/yyyy à HH:mm').format(DateTime.now());
      final summary =
          '${range.low} à ${range.high} min au niveau mesuré de ${(now['percent'] as num).round()} % · $at';
      await _file.writeAsString(jsonEncode({'summary': summary}), flush: true);
      _result = summary;
      _end('Essai terminé. Vos réglages sont conservés.', issue: false);
    } catch (_) {
      _end('La mesure n’a pas pu être sauvegardée.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _end(String message, {bool issue = true}) {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _gps?.cancel();
    _gps = null;
    _start = null;
    if (mounted) {
      setState(() {
        _message = message;
        _issue = issue;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    _gps?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), library = widget.library;
    final packs = [...library.packs.values, ...library.dayPacks.values];
    final bytes = packs
        .where((p) => widget.event == null || p.id == widget.event)
        .fold<int>(0, (n, p) => n + p.size);
    final waiting = library.recordings.length;
    final running = _start != null;
    final c = theme.colorScheme;
    final caption = theme.textTheme.bodySmall?.copyWith(
      color: c.onPrimaryContainer,
    );
    final volume = NumberFormat('0.0', 'fr_FR').format(bytes / 1e6);

    Widget fact(IconData icon, String text, {Color? color}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Icon(icon, size: 20, color: color ?? c.secondary),
        Expanded(
          child: Text(text, style: TextStyle(color: color)),
        ),
      ],
    );

    return EventWorkspace(
      title: 'Autonomie du téléphone',
      body: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            EventPanel(
              highlighted: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Row(
                    spacing: 12,
                    children: [
                      const RideIconTile(Icons.battery_saver_outlined),
                      Expanded(
                        child: Text(
                          running ? 'Mesure en cours' : 'GPS et voix',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  if (_restoring)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Lecture de la dernière mesure',
                    )
                  else if (running) ...[
                    Text(
                      'Durée · $_minutes min',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: c.secondary,
                      ),
                    ),
                    LinearProgressIndicator(
                      value: (_minutes / 5).clamp(0, 1),
                      borderRadius: BorderRadius.circular(4),
                      semanticsLabel: 'Durée minimale de 5 minutes',
                    ),
                    Text(
                      _minutes < 5
                          ? 'Verrouillez l’écran et restez à l’arrêt pendant au moins 5 minutes.'
                          : 'Durée minimale atteinte. Vous pouvez prolonger l’essai si la batterie a peu baissé.',
                    ),
                    fact(
                      Icons.gps_fixed_rounded,
                      'GPS toutes les 2 s · ${_signal.fixes} relevés écran éteint',
                    ),
                    fact(
                      Icons.volume_up_outlined,
                      _heard
                          ? 'Voix testée écran éteint'
                          : 'Voix à vérifier écran éteint',
                    ),
                  ] else ...[
                    if (_message case final message?)
                      Semantics(
                        liveRegion: true,
                        child: fact(
                          _issue
                              ? Icons.info_outline_rounded
                              : Icons.check_circle_outline_rounded,
                          message,
                          color: _issue ? c.error : c.secondary,
                        ),
                      ),
                    if (_result case final summary?) ...[
                      const EventSectionTitle('Dernière estimation'),
                      Text(summary, style: theme.textTheme.titleMedium),
                    ] else
                      const Text('Aucune mesure exploitable sur ce téléphone.'),
                    Text(
                      'La batterie du vélo est indépendante. Le froid, la luminosité et le réseau peuvent modifier cette estimation.',
                      style: caption,
                    ),
                  ],
                ],
              ),
            ),
            EventPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (!running) ...[
                    const EventSectionTitle('Essai à l’arrêt'),
                    fact(
                      Icons.power_off_outlined,
                      'À l’extérieur, débranchez le téléphone et activez le GPS.',
                    ),
                    fact(
                      Icons.phonelink_lock_rounded,
                      'Après le message vocal, verrouillez l’écran et restez sur place.',
                    ),
                    fact(
                      Icons.timer_outlined,
                      'Après au moins 5 minutes, rouvrez HollyBike et terminez la mesure.',
                    ),
                  ],
                  if (_busy)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Vérification en cours',
                    )
                  else if (running) ...[
                    FilledButton.icon(
                      onPressed: _minutes < 5 ? null : _finish,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text(
                        'Terminer la mesure',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _end('Essai annulé.', issue: false),
                      child: const Text('Annuler'),
                    ),
                  ] else
                    FilledButton.icon(
                      onPressed: _restoring ? null : _begin,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text(
                        'Tester le mode économe',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  Text(
                    'Aucun trajet enregistré ni envoyé. Vos réglages ne changent pas.',
                    style: caption,
                  ),
                ],
              ),
            ),
            const EventSectionTitle('Stockage local'),
            EventPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Row(
                    spacing: 12,
                    children: [
                      const RideIconTile(Icons.storage_outlined),
                      Expanded(
                        child: Text(
                          _bytes == null
                              ? 'Espace libre inconnu'
                              : '${(_bytes! / 1e6).floor()} Mo libres',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  fact(Icons.map_outlined, 'Cartes et tracés · $volume Mo'),
                  fact(
                    Icons.route_outlined,
                    'Journaux sur le téléphone · $waiting',
                  ),
                  Text(
                    'Prévoyez environ 0,25 Mo par heure de journal. Gérez les cartes et les journaux séparément dans « Sorties hors connexion ».',
                    style: caption,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
