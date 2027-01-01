import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/cycling/cycle_gpx.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'guide_workout.dart';
import 'sensor_chart.dart';
import 'sensors.dart';
import 'training_run.dart';

export 'sensor_chart.dart';
export 'sensors.dart' show openSensors;

part 'training_view.dart';

Future<void> openTraining(
  BuildContext context, {
  required JsonMap session,
  required List<String> bikes,
  required ClubSubmit submit,
}) => openClubPage(
  context,
  (api) => TrainingPage(
    scope: accountFolder(api.session),
    session: session,
    bikes: bikes,
    garage: CycleGarage(api.session),
    submit: submit,
  ),
);

/// Checkpoints are local to the active account and written in order.
class TrainingStore {
  final String scope;
  final int id;
  final Future<Directory> Function() directory;
  TrainingStore(
    this.scope,
    this.id, {
    this.directory = getApplicationSupportDirectory,
  });
  Future<File> file() async =>
      File('${(await directory()).path}/season-$scope/workout-$id.json');
  Future<JsonMap?> read() async {
    final path = await file();
    return await path.exists()
        ? jsonDecode(await path.readAsString()) as JsonMap
        : null;
  }

  Future<void> _tail = Future.value();
  Future<void> write(JsonMap? data) {
    final body = data == null ? null : jsonEncode(data);
    final operation = _tail.then((_) async {
      final target = await file();
      final temp = File('${target.path}.tmp');
      if (body == null) {
        for (final f in [target, temp]) {
          if (await f.exists()) await f.delete();
        }
      } else {
        await target.parent.create(recursive: true);
        await temp.writeAsString(body, flush: true);
        await temp.rename(target.path);
      }
    });
    _tail = operation.catchError((_) {});
    return operation;
  }
}

class TrainingPage extends StatefulWidget {
  final String scope;
  final JsonMap session;
  final List<String> bikes;
  final CycleGarage? garage;
  final ClubSubmit submit;
  final TrainingStore? store;
  const TrainingPage({
    super.key,
    required this.scope,
    required this.session,
    required this.bikes,
    required this.submit,
    this.garage,
    this.store,
  });
  @override
  State<TrainingPage> createState() => _TrainingPageState();
}

class _TrainingPageState extends State<TrainingPage>
    with WidgetsBindingObserver {
  late final _store =
      widget.store ?? TrainingStore(widget.scope, session['id']);
  JsonMap get session => widget.session;
  String get activity => session['activity'];
  String get title => session['name'];
  List<String> get bikes =>
      widget.bikes.where((s) => s.startsWith('c:$activity:')).toSet().toList();
  List<CycleProfile> _profiles = [];
  String? _bike;
  CycleProfile? get _profile =>
      _profiles.where((p) => 'c:${p.activity}:${p.name}' == _bike).firstOrNull;
  SoloPlan? _route;
  TrainingRun? _run;
  BikeSensors? _sensors;
  bool _indoor = false,
      _electric = false,
      _busy = true,
      _errorLoading = false,
      _sent = false,
      _foreground = true;
  double _load = 0;
  String? _error, _gpsWarning;
  int _lastStored = -1, _lastIndex = -1;
  Timer? _timer, _finishWait, _signal;
  StreamSubscription<Position>? _gps;
  final _stream = StreamController<Position>.broadcast(sync: true);
  Position? _lastFix, _fresh;
  int? _movingAt;
  double? _pendingMeters;
  static const _display = MethodChannel('com.hollybike/ride_display');
  int get now => DateTime.now().millisecondsSinceEpoch;
  void update(VoidCallback callback) => setState(callback);
  bool get _moving =>
      _run?.indoor == false && _movingAt != null && now - _movingAt! < 12000;
  bool get _located =>
      _lastFix != null &&
      now - _lastFix!.timestamp.millisecondsSinceEpoch < 10000;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      _profiles = await widget.garage?.load() ?? [];
      final json = await _store.read();
      if (!mounted) return;
      if (json != null) {
        final latest = TrainingRun.restore(session, json);
        _run = latest;
        _indoor = latest.indoor;
        _bike = latest.bike;
        _electric = latest.electric;
        _load = latest.load;
      } else {
        _bike = bikes.firstOrNull;
        _electric = _profile?.electric ?? false;
        _load = _profile?.load ?? 0;
      }
    } catch (_) {
      _errorLoading = true;
      _error = 'Impossible de reprendre cette séance. Les blocs ou la copie locale ont changé.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on FormatException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Action interrompue. Vérifiez le stockage ou la connexion.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkpoint({bool force = false}) async {
    final run = _run;
    if (_sent || run == null) return;
    if (!force && _lastIndex == run.index && run.seconds - _lastStored < 15) {
      return;
    }
    _lastStored = run.seconds;
    _lastIndex = run.index;
    try {
      await _store.write(run.checkpoint(session));
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'La copie locale n’a pas pu être enregistrée. Vérifiez le stockage.',
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      unawaited(_checkpoint(force: true));
    } else if (_timer != null) {
      _tick();
      if (_run?.navigating == false) unawaited(_awake(true));
    }
  }

  Future<void> _awake(bool value) async {
    try {
      await _display.invokeMethod<void>('keepAwake', value);
    } catch (_) {}
  }

  void _detach({bool keepNavigation = false}) {
    _timer?.cancel();
    _timer = null;
    if (!keepNavigation) {
      unawaited(_gps?.cancel());
      _gps = null;
    }
    _sensors?.dispose();
    _sensors = null;
    if (_run != null && !_run!.navigating) unawaited(_awake(false));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_timer != null) unawaited(_checkpoint(force: true));
    _finishWait?.cancel();
    _signal?.cancel();
    _detach();
    unawaited(_stream.close());
    _run?.dispose();
    super.dispose();
  }

  Future<void> _chooseGpx() async {
    final selected = await importCycleGpx(
      context,
      _profile ?? CycleProfile(activity: activity),
    );
    if (mounted && selected != null) setState(() => _route = selected);
  }

  Future<void> _navigate() async {
    final run = _run;
    final plan = _route;
    if (!mounted ||
        run == null ||
        plan == null ||
        _gps == null ||
        _moving ||
        run.indoor ||
        run.navigating) {
      return;
    }
    run.navigating = true;
    run.guidance(now, quiet: true);
    try {
      await openGuidance(
        context,
        title: title,
        track: compute(prepareReplay, plan.route),
        activity: activity,
        kph: _profile?.kph,
        positions: _stream.stream,
        training: run,
      );
    } finally {
      run.navigating = false;
      if (mounted) {
        if (!run.finished) {
          unawaited(_awake(true));
        } else {
          _finishTracking();
        }
        setState(() {});
      }
    }
  }

  Future<bool> _locationGranted() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && mounted) {
        permission = await Geolocator.requestPermission();
      }
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  void _position(Position p) {
    final run = _run;
    if (!mounted || run == null || run.indoor) return;
    _stream.add(p);
    final stamp = p.timestamp.millisecondsSinceEpoch;
    if (stamp < run.recordingFrom && !run.paused) return;
    final prev = _lastFix;
    if (p.accuracy < 0 ||
        !p.accuracy.isFinite ||
        p.accuracy > 35 ||
        !p.latitude.isFinite ||
        !p.longitude.isFinite ||
        p.latitude.abs() > 90 ||
        p.longitude.abs() > 180 ||
        now - stamp > 10000 ||
        stamp > now + 3000 ||
        prev != null && !p.timestamp.isAfter(prev.timestamp)) {
      return;
    }
    if (p.speed.isFinite && p.speed > 1.2) _movingAt = now;
    if (run.paused || run.finished) {
      _lastFix = p;
      return;
    }
    final dt = prev == null
        ? 0
        : p.timestamp.difference(prev.timestamp).inMilliseconds;
    if (prev != null && dt < 300) return;
    final distance = prev == null
        ? 0.0
        : Geolocator.distanceBetween(
            prev.latitude,
            prev.longitude,
            p.latitude,
            p.longitude,
          );
    final connected =
        prev != null &&
        prev.timestamp.millisecondsSinceEpoch >= run.recordingFrom &&
        dt <= 10000;
    if (connected && distance * 1000 / dt > 40) return;
    _lastFix = p;
    _gpsWarning = null;
    _fresh = p;
    if (!connected) return;
    if (distance * 1000 / dt > 2 && distance > p.accuracy) _movingAt = now;
    if (p.speed >= 0 && p.speed < .5 || distance < .6) return;
    _pendingMeters = (_pendingMeters ?? 0) + distance;
  }

  void _finishTracking() {
    // Stop saving GPS data on the last block, but keep delivering fixes
    // to the route guidance until the rider explicitly leaves it.
    _detach(keepNavigation: _run?.navigating == true);
    if (_moving) {
      _finishWait?.cancel();
      _finishWait = Timer(const Duration(seconds: 13), () {
        if (mounted) setState(() {});
      });
    }
  }

  void _tick() {
    final run = _run;
    if (!mounted || run == null) return;
    final time = now;
    if (!run.paused && !run.finished) {
      final point = _fresh;
      final data =
          _sensors?.sample(time, since: run.recordingFrom) ??
          <String, dynamic>{};
      if (point != null &&
          point.speed.isFinite &&
          point.speed >= 0 &&
          point.speed <= 40) {
        data.putIfAbsent('speed', () => point.speed * 3.6);
      }
      final pulse = run.tick(
        time,
        delta: _pendingMeters,
        metrics: data,
        location: {
          if (point != null) ...{
            'lat': point.latitude,
            'lon': point.longitude,
            if (point.altitude.isFinite &&
                point.altitude >= -500 &&
                point.altitude <= 10000 &&
                point.altitudeAccuracy > 0 &&
                point.altitudeAccuracy < 50)
              'altitude': point.altitude,
          },
        },
      );
      if (pulse && _foreground) {
        // A position and a timer can arrive on the same frame. Give the
        // guidance engine a chance to announce the corner before vibrating.
        _signal?.cancel();
        _signal = Timer(const Duration(milliseconds: 220), () {
          if (mounted && _foreground && run.canPulse(now)) {
            unawaited(pulseTraining());
          }
        });
      }
    }
    _pendingMeters = null;
    _fresh = null;
    if (run.finished) {
      _finishTracking();
      unawaited(_checkpoint(force: true));
    } else {
      unawaited(_checkpoint());
    }
    setState(() {});
  }

  Future<void> _start() async {
    // Never even query location permissions or services on the indoor path.
    final gps = !_indoor && await _locationGranted();
    if (!mounted) return;
    if (!_indoor && !gps) {
      final ok = await confirmClub(
        context,
        'GPS indisponible',
        'Continuer au minuteur ? Les blocs en distance demanderont un passage manuel à l’arrêt.',
        'Continuer sans GPS',
      );
      if (!ok || !mounted) return;
      _gpsWarning = 'GPS indisponible · minuteur seul';
    }
    final run = _run ??= TrainingRun(
      session,
      start: now,
      indoor: _indoor,
      electric: _electric,
      load: _load,
      bike: _bike,
    );
    run.resume(now);
    final sensors = BikeSensors(widget.scope, _bike ?? '');
    _sensors = sensors;
    unawaited(sensors.start());
    if (gps) {
      try {
        _gps =
            Geolocator.getPositionStream(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.bestForNavigation,
                distanceFilter: 0,
              ),
            ).listen(
              _position,
              onError: (_) {
                if (mounted) setState(() => _gpsWarning = 'Signal GPS perdu');
              },
            );
      } catch (_) {
        _gpsWarning = 'GPS indisponible · minuteur seul';
      }
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    unawaited(_awake(true));
    await _checkpoint(force: true);
    if (mounted && _gps != null && _route != null) unawaited(_navigate());
  }

  Future<void> _controls() async {
    final run = _run!;
    if (_moving) return;
    if (!run.indoor &&
        !_located &&
        (!await confirmGroupStop(context, 'Commandes de séance') ||
            !mounted ||
            _moving)) {
      return;
    }
    if (!mounted) return;
    await workoutControls(context, run, locked: () => !mounted || _moving);
    if (!mounted) return;
    _tick();
    await _checkpoint(force: true);
  }

  Future<void> _save() async {
    final run = _run!;
    if (!run.indoor &&
        _movingAt != null &&
        !_located &&
        (!await confirmGroupStop(context, 'Enregistrer le bilan') ||
            !mounted)) {
      return;
    }
    await _store.write(run.checkpoint(session));
    if (!mounted) return;
    final success = await widget.submit({
      'action': 'finish',
      'id': session['id'],
      'result': run.result,
    });
    if (!success) {
      _error = 'Envoi non confirmé. Le bilan reste dans la copie locale de cette séance.';
      return;
    }
    _sent = true;
    await _store.write(null);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _discard() async {
    if (!await confirmClub(
          context,
          'Effacer la copie locale ?',
          'Les blocs enregistrés sur cet appareil seront perdus.',
          'Effacer',
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    await _store.write(null);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _leave() async {
    if (_moving || _busy) return;
    final run = _run;
    if (run != null && _timer != null && !run.finished) {
      if (!run.indoor &&
          !_located &&
          (!await confirmGroupStop(context, 'Quitter la séance') ||
              !mounted ||
              _moving)) {
        return;
      }
      if (!mounted ||
          !await confirmClub(
            context,
            'Suspendre cette séance ?',
            'Les blocs déjà effectués resteront sur ce téléphone. Rouvrez la séance pour la reprendre.',
            'Suspendre',
          ) ||
          !mounted ||
          _moving) {
        return;
      }
      run.pause();
      await _checkpoint(force: true);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    final recording = _timer != null && run != null && !run.finished;
    return PopScope(
      canPop: !recording && !_busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_busy) unawaited(_leave());
      },
      child: EventWorkspace(
        title: run?.finished == true
            ? 'Bilan de séance'
            : recording
            ? (_indoor ? 'En intérieur' : 'Mode Ride vélo')
            : 'Ma séance',
        onBack: _leave,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Expanded(
              child: _errorLoading
                  ? Center(
                      child: TextButton(
                        onPressed: () => _perform(_discard),
                        child: const Text('Effacer la copie locale'),
                      ),
                    )
                  : run == null
                  ? (_busy ? const SizedBox.shrink() : preparation())
                  : run.finished
                  ? summary(run)
                  : recording
                  ? active(run)
                  : resume(run),
            ),
          ],
        ),
      ),
    );
  }
}
