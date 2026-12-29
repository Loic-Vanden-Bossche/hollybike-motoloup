import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'group_board.dart';
import 'group_sheets.dart';
import 'ride_group.dart';

Future<bool> confirmGroupStop(BuildContext context, String title) async =>
    await showGroupSheet<bool>(context, SignalSheet.stopped(title)) == true;

class SignalSheet extends StatefulWidget {
  final String? current;
  final String? meeting;
  final String? approachTitle;
  final String? stopTitle;
  final bool sharePoint;
  const SignalSheet({super.key, required this.current})
    : meeting = null,
      stopTitle = null,
      sharePoint = false,
      approachTitle = null;
  const SignalSheet.regroup({
    super.key,
    required String destination,
    this.approachTitle,
  }) : meeting = destination,
       stopTitle = null,
       sharePoint = false,
       current = null;
  const SignalSheet.stopped(
    this.stopTitle, {
    super.key,
    this.sharePoint = false,
  }) : meeting = null,
       approachTitle = null,
       current = null;
  @override
  State<SignalSheet> createState() => _SignalSheetState();
}

/// The location stream is local to this sheet. It does not enable position
/// sharing, change recording preferences or place coordinates in a command.
class _SignalSheetState extends State<SignalSheet> with WidgetsBindingObserver {
  // A slow climb or pushing a bike is still movement.
  late final _check = StopCheck(threshold: widget.stopTitle == null ? 1 : .4);
  StreamSubscription<Position>? _gps;
  late final Timer _ticker;
  Timer? _timeout;
  Position? _previous;
  String? _error;
  bool _active = true;
  bool _manual = false, _moving = false;
  int _version = 0;
  int get now => DateTime.now().millisecondsSinceEpoch;
  bool get ready => _active && _error == null && _check.stopped(now);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_active && _previous != null && !_check.stopped(now)) setState(() {});
    });
    _start(ask: widget.stopTitle == null || widget.sharePoint);
  }

  void _stop() {
    _timeout?.cancel();
    _version++;
    _check.reset();
    _previous = null;
    _gps?.cancel();
    _gps = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active) {
      _stop();
    } else {
      _start(ask: false);
    }
  }

  Future<void> _start({required bool ask}) async {
    _stop();
    final version = _version;
    bool valid() => mounted && _active && version == _version;
    void fail(String reason) {
      if (!valid()) return;
      _stop();
      setState(() => _error = reason);
    }

    setState(() {
      _error = null;
      _manual = false;
    });
    try {
      var permission = await Geolocator.checkPermission();
      if (!valid()) return;
      if (ask && permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (!valid()) return;
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        _manual = widget.stopTitle != null && !widget.sharePoint && !_moving;
        fail('Autorisez la localisation pour vérifier l’arrêt.');
        if (ask &&
            widget.stopTitle == null &&
            permission == LocationPermission.deniedForever) {
          await Geolocator.openAppSettings();
        }
        return;
      }
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!valid()) return;
      if (!enabled) {
        _manual = widget.stopTitle != null && !widget.sharePoint && !_moving;
        fail('Activez le GPS pour vérifier l’arrêt.');
        if (ask && widget.stopTitle == null) {
          await Geolocator.openLocationSettings();
        }
        return;
      }
      void listenForFix() {
        _timeout?.cancel();
        _timeout = Timer(
          const Duration(seconds: 20),
          () => fail('Aucune position GPS récente. Réessayez à ciel ouvert.'),
        );
      }

      listenForFix();
      _gps =
          Geolocator.getPositionStream(
            locationSettings: AndroidSettings(
              forceLocationManager: true,
              accuracy: LocationAccuracy.high,
              distanceFilter: 0,
              intervalDuration: const Duration(seconds: 1),
            ),
          ).listen(
            (p) {
              if (!valid()) return;
              if (widget.sharePoint &&
                  !(p.latitude.abs() <= 90 && p.longitude.abs() <= 180)) {
                fail(
                  'Point GPS indisponible. Réessayez ou envoyez sans position.',
                );
                return;
              }
              if (p.accuracy >= 0 &&
                  p.accuracy <= (widget.meeting == null ? 50 : 40) &&
                  p.speed >= 0 &&
                  (now - p.timestamp.millisecondsSinceEpoch).abs() <= 6000) {
                listenForFix();
              }
              final last = _previous;
              final distance = last == null
                  ? 0.0
                  : Geolocator.distanceBetween(
                      last.latitude,
                      last.longitude,
                      p.latitude,
                      p.longitude,
                    );
              setState(() {
                _previous = p;
                _check.accept(
                  now: now,
                  time: p.timestamp.millisecondsSinceEpoch,
                  speed: p.speed,
                  accuracy: widget.meeting != null && p.accuracy > 40
                      ? double.infinity
                      : p.accuracy,
                  distance: distance,
                );
                if (_check.moving) _moving = true;
                if (_check.stopped(now)) _moving = false;
              });
            },
            onError: (_) => fail('Signal GPS indisponible.'),
            onDone: () => fail('Vérification interrompue.'),
          );
    } catch (_) {
      fail('Vérification GPS indisponible.');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.cancel();
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message =
        _error ??
        (_check.moving
            ? 'En mouvement · Arrêtez-vous pour continuer.'
            : 'Vérification de l’arrêt par GPS…');
    if (widget.stopTitle case final title?) {
      final fix = _previous;
      final coordinates = widget.sharePoint && ready && fix != null
          ? '${fix.latitude.toStringAsFixed(5)}, ${fix.longitude.toStringAsFixed(5)}'
          : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          RideSheetHeader(title: title, icon: Icons.local_parking_rounded),
          Text(
            _manual
                ? 'Le GPS est désactivé ou non autorisé. Confirmez uniquement à l’arrêt.'
                : coordinates != null
                ? 'Point à transmettre · $coordinates'
                : ready
                ? 'Arrêt vérifié sur ce téléphone. Aucune position transmise.'
                : message,
          ),
          if (_error != null && !_manual)
            TextButton(
              onPressed: () => _start(ask: widget.sharePoint),
              child: const Text('Réessayer'),
            ),
          FilledButton(
            onPressed: ready || _manual
                ? () {
                    if (widget.sharePoint) {
                      if (ready && fix != null && _previous == fix) {
                        Navigator.pop(context, fix);
                      }
                    } else if (_active && (ready || _manual)) {
                      Navigator.pop(context, true);
                    }
                  }
                : null,
            child: Text(
              widget.sharePoint
                  ? 'Envoyer avec ce point'
                  : _manual
                  ? 'Je suis à l’arrêt'
                  : 'Confirmer',
            ),
          ),
        ],
      );
    }
    if (widget.meeting case final destination?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          RideSheetHeader(
            title: widget.approachTitle ?? 'Rejoindre le groupe',
            icon: widget.approachTitle == null
                ? Icons.groups_rounded
                : Icons.navigation_rounded,
          ),
          Row(
            spacing: 10,
            children: [
              const Icon(Icons.flag_rounded),
              Expanded(
                child: Text(
                  destination,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          Text(
            widget.approachTitle != null
                ? 'Le calcul en ligne transmet votre position et cette destination au calculateur routier via HollyBike. Ce guidage ne démarre ni enregistrement ni partage de position.'
                : 'Vérifiez que le groupe vous attend à ce point. Le calcul en ligne transmet votre position et cette destination au calculateur routier via HollyBike. Votre partage de position reste inchangé.',
          ),
          if (!ready) Text(message),
          if (_error != null)
            TextButton(
              onPressed: () => _start(ask: true),
              child: const Text('Réessayer'),
            ),
          FilledButton.icon(
            onPressed: ready
                ? () {
                    if (ready) Navigator.pop(context, _previous);
                  }
                : null,
            icon: const Icon(Icons.directions_rounded),
            label: const Text('Calculer et guider'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
        ],
      );
    }
    return SignalChoices(
      current: widget.current,
      ready: ready,
      message: message,
      retry: _error == null ? null : () => _start(ask: true),
      onSelect: (value) {
        if (!ready) return;
        Navigator.pop(context, <String, dynamic>{
          'action': 'signal',
          'value': value,
        });
      },
    );
  }
}

class SignalChoices extends StatelessWidget {
  const SignalChoices({
    super.key,
    required this.current,
    required this.ready,
    required this.message,
    required this.onSelect,
    this.retry,
  });
  final String? current;
  final bool ready;
  final String message;
  final VoidCallback? retry;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const RideSheetHeader(title: 'Mon statut', icon: Icons.sensors_rounded),
        Row(
          spacing: 8,
          children: [
            Icon(
              ready ? Icons.check_circle_rounded : Icons.lock_outline_rounded,
              color: ready ? c.secondary : c.tertiary,
              size: 18,
            ),
            Expanded(
              child: Text(
                ready ? 'À l’arrêt · Visible par le groupe' : message,
                style: TextStyle(
                  color: ready ? c.secondary : c.tertiary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (retry != null)
          TextButton(onPressed: retry, child: const Text('Réessayer')),
        const SizedBox(height: 2),
        for (final item in rideSignals.entries)
          _option(context, item.key, item.value),
        if (current != null)
          TextButton(
            onPressed: ready ? () => onSelect('clear') : null,
            child: const Text('Effacer mon statut'),
          ),
        Text(
          'La vérification reste sur ce téléphone. Le statut ne contient pas votre position.',
          style: TextStyle(
            color: c.onPrimaryContainer,
            fontSize: 12,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _option(BuildContext context, String key, String label) {
    final c = Theme.of(context).colorScheme;
    final color = ready ? signalColor(c, key) : c.onPrimaryContainer;
    final selected = key == current;
    return Semantics(
      selected: selected,
      button: true,
      enabled: ready,
      child: Material(
        color: color.withValues(alpha: selected ? 0.17 : .07),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: color.withValues(alpha: selected ? 0.65 : .19),
          ),
        ),
        child: InkWell(
          onTap: ready ? () => onSelect(key) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            child: Row(
              spacing: 12,
              children: [
                Icon(signalIcon(key), color: color),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: ready ? c.onPrimary : c.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_rounded, color: color, size: 18)
                else if (ready)
                  Icon(Icons.send_rounded, color: color, size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
