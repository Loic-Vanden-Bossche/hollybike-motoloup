import 'package:hollybike/event/practice/step_practice.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/group/crew_panel.dart';
import 'package:hollybike/event/group/ride_group_screen.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/fuel/fuel_selection.dart';
import 'package:hollybike/journey/navigation/drive_radar.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/solo/free_ride_fallback.dart';
import 'package:hollybike/solo/solo_destination.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:material_ui/material_ui.dart';

/// The dashboard observes a foreground GPS stream. It never starts or stops
/// the recording service, and does not send the rider's fixes to the group.
class RideMode extends StatefulWidget {
  final int eventId;
  final RideStage stage;
  final UserPositionsBloc? people;
  final Stream<Position>? privateGps;
  final SoloRide? personalRide;
  final ({OfflineLibrary library, SoloRide ride})? recording;

  const RideMode({
    super.key,
    required this.eventId,
    required this.stage,
    required UserPositionsBloc this.people,
  }) : privateGps = null,
       personalRide = null,
       recording = null;

  RideMode.personal({
    super.key,
    required SoloRide ride,
    required String title,
    required String route,
    required Stream<Position> fixes,
  }) : stage = RideStage.personal(title, route, ride.activity),
       eventId = 0,
       people = null,
       personalRide = ride,
       recording = null,
       privateGps = fixes;

  RideMode.free({
    super.key,
    required SoloRide ride,
    required OfflineLibrary library,
  }) : stage = RideStage.personal('Balade libre', null, ride.activity),
       eventId = 0,
       people = null,
       personalRide = ride,
       recording = (library: library, ride: ride),
       privateGps = library.personalPositions;

  static Future<void> open(BuildContext context) {
    final details = context.read<EventDetailsBloc>();
    final people = context.read<UserPositionsBloc>();
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BlocBuilder<EventDetailsBloc, EventDetailsState>(
          bloc: details,
          builder: (context, state) {
            final event = state.eventDetails;
            final stage = event == null ? null : RideStage.current(event);
            if (stage == null ||
                state is DeleteEventSuccess ||
                state is LeaveEventSuccess) {
              return Scaffold(
                appBar: AppBar(title: const Text('Mode Ride')),
                body: const Center(
                  child: Text('Cette étape n’est plus disponible.'),
                ),
              );
            }
            return RideMode(
              key: ValueKey((stage.stepId, stage.journeyId, stage.riderId)),
              eventId: event!.event.id,
              stage: stage,
              people: people,
            );
          },
        ),
      ),
    );
  }

  @override
  State<RideMode> createState() => _RideModeState();
}

class _RideModeState extends State<RideMode> with WidgetsBindingObserver {
  static const _display = MethodChannel('com.hollybike/ride_display');
  final _map = GlobalKey<RideMapState>();
  late final _radar = DriveRadar((value) {
    _map.currentState?.liveRadar(value);
  });
  bool _radarEnabled = false;
  late final SessionKey? _session;
  late final FuelRepository? _fuel;
  late final FuelPreferences? _preferences;
  StreamSubscription<Position>? _gps;
  Timer? _refresh;
  Set<int> _stationIds = {};
  bool _sharing = false;
  Map<String, dynamic>? _group;
  bool _ready = false;
  bool _failed = false;
  bool _current = false;
  bool _running = false;
  bool _asking = false;
  bool _asked = false;
  bool _foreground = true;
  bool _choosing = false;
  int? _recordedCount;
  int _version = 0;
  bool get _active => mounted && _current && _foreground && _ready && !_failed;

  @override
  void initState() {
    super.initState();
    final recording = widget.recording;
    if (recording != null) {
      _session = recording.library.session;
      _fuel = null;
      _preferences = null;
      recording.library.addListener(_syncRecording);
    } else {
      _session = context.read<AuthBloc>().state.authSession?.key;
      _fuel = FuelRepository(context.read<DioClient>());
      _preferences = FuelPreferences.current(context);
    }
    widget.people?.crew?.startRide();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current = ModalRoute.isCurrentOf(context) ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  Future<void> _awake(bool value) async {
    try {
      await _display.invokeMethod<void>('keepAwake', value);
    } on PlatformException {
      // The dashboard also works with the device's default screen timeout.
    } on MissingPluginException {
      // Older hosts have no window flag handler.
    }
  }

  void _sync() {
    if (_active == _running) return;
    _running = _active;
    _version++;
    unawaited(_awake(_running));
    _map.currentState?.liveActive(_running);
    _radar.active = _running && _radarEnabled;
    if (!_running) {
      _recordedCount = null;
      _refresh?.cancel();
      _gps?.cancel();
      _gps = null;
      return;
    }
    if (!_asking) unawaited(_locate(ask: !_asked));
    if (widget.recording != null) {
      _syncRecording();
      return;
    }
    if (widget.stage.activity != 'moto') return;
    unawaited(_stations(_version));
    _refresh = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (timer.tick % 15 == 0) {
        unawaited(_stations(_version));
      } else if (_sharing) {
        unawaited(_readGroup(_version));
      }
    });
  }

  // The recorder publishes positions every second, but its durable journal
  // owns the distance and elapsed time. Only refresh the trail on a write.
  void _syncRecording() {
    if (!_active) return;
    final (:library, :ride) = widget.recording!;
    if (library.closed || ride.saved || library.active != ride.journal) return;
    final count = ride.path.length;
    if (count == _recordedCount) return;
    _recordedCount = count;
    _map.currentState?.liveRecording({
      'meters': ride.meters,
      'seconds': ride.seconds,
      'ascent': ride.ascent,
      'trail': ride.recentTrail,
    });
  }

  void _fix(Position p, int version) {
    if (!_active || version != _version) return;
    if (!p.latitude.isFinite || !p.longitude.isFinite || !p.accuracy.isFinite) {
      return;
    }
    _map.currentState?.liveFix({
      'point': [p.longitude, p.latitude],
      'time': p.timestamp.millisecondsSinceEpoch,
      'accuracy': p.accuracy,
      if (p.speed.isFinite) 'speed': p.speed,
      if (p.heading.isFinite) 'heading': p.heading,
    });
  }

  Future<void> _locate({required bool ask}) async {
    if (widget.privateGps case final stream?) {
      await _gps?.cancel();
      if (!_active) return;
      final version = _version;
      _gps = stream.listen(
        (p) => _fix(p, version),
        onError: (_) {
          if (_active && version == _version) {
            _map.currentState?.liveIssue('GPS indisponible');
          }
        },
        onDone: () {
          if (_active && version == _version) {
            _map.currentState?.liveIssue(
              'GPS interrompu · Revenez à la balade pour reprendre',
            );
          }
        },
      );
      return;
    }
    if (_asking || !_active) return;
    _asking = true;
    try {
      await _gps?.cancel();
      _gps = null;
      var permission = await Geolocator.checkPermission();
      if (!_active) return;
      if (permission == LocationPermission.denied && ask) {
        _asked = true;
        permission = await Geolocator.requestPermission();
      } else if (permission == LocationPermission.deniedForever &&
          ask &&
          _asked) {
        await Geolocator.openAppSettings();
      }
      if (!_active) return;
      _asked = true;
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        await _map.currentState?.liveIssue('Position non autorisée');
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (!_active) return;
        _map.currentState?.liveIssue('GPS désactivé');
        if (ask) await Geolocator.openLocationSettings();
        return;
      }
      if (!_active) return;
      _map.currentState?.liveIssue(null);
      final version = _version;
      _gps =
          Geolocator.getPositionStream(
            locationSettings: AndroidSettings(
              forceLocationManager: true,
              accuracy: LocationAccuracy.high,
              distanceFilter: 0,
              intervalDuration: const Duration(seconds: 1),
            ),
          ).listen(
            (p) => _fix(p, version),
            onError: (_) {
              if (_active && version == _version) {
                _map.currentState?.liveIssue('GPS indisponible');
              }
            },
          );
    } catch (_) {
      if (_active) _map.currentState?.liveIssue('GPS indisponible');
    } finally {
      _asking = false;
    }
  }

  Future<void> _readGroup(int version) async {
    final stepId = widget.stage.stepId;
    if (stepId == null || !_active || version != _version) return;
    final result = await _fuel!.groupRange(stepId);
    if (!_active || version != _version) return;
    _group = result;
    if (result != null) _sharing = result['sharing'] == true;
    await _map.currentState?.liveFuel({'group': _group});
  }

  Future<Map<String, dynamic>?> _route(Map<String, dynamic> trip) async {
    if (!_active || !_stationIds.contains(trip['stationId'])) return null;
    final version = _version;
    final route = await _fuel!.route(trip);
    if (route == null || !_active || version != _version) return null;
    return {
      for (final k in ['meters', 'toPumpMeters', 'extraMeters', 'extraSeconds'])
        k: route[k],
    };
  }

  Future<void> _stations(int version) async {
    final track = await _map.currentState?.preparedTrack;
    if (track == null || !_active || version != _version) return;
    final centers = FuelRepository.samples(jsonDecode(track)['points'] as List);
    final prefs = await _preferences?.read() ?? {};
    if (!_active || version != _version) return;
    _group = null;
    if (prefs['bike'] != null) unawaited(_readGroup(version));
    final cached = await _fuel!.cached();
    Future<void> display(
      Map<String, dynamic>? catalog, {
      bool offline = false,
    }) async {
      if (!_active || version != _version) return;
      final stations = catalog?['stations'] as List?;
      _stationIds = {for (final s in stations ?? []) s['id'] as int};
      await _map.currentState?.liveFuel({
        'preferences': prefs,
        'stations': stations,
        'group': _group,
        'offline': offline,
      });
    }

    await display(cached, offline: true);
    if (!_active || version != _version) return;
    final data = await _fuel.catalog(centers);
    if (data != null) await display(data);
  }

  // Guidance covers this route while the dashboard GPS is suspended.
  bool get _canOpen =>
      mounted &&
      _foreground &&
      ModalRoute.of(context)?.isActive == true &&
      _session != null &&
      context.read<AuthBloc>().state.authSession?.key == _session;

  Future<void> _openGroup() async {
    if (!_canOpen) return;
    final people = widget.people;
    if (people == null ||
        people.isClosed ||
        !people.canSeeUserPositions ||
        people.crew?.self != widget.stage.riderId ||
        people.crew?.api.eventId != widget.eventId) {
      return;
    }
    await RideGroupScreen.open(
      context,
      widget.eventId,
      widget.stage.riderId,
      people,
    );
  }

  Future<void> _guide({FuelSelection? initialStop}) async {
    if (_choosing ||
        !_canOpen ||
        !_current ||
        widget.people?.isClosed == true) {
      return;
    }
    _choosing = true;
    try {
      var title = widget.stage.title;
      Future<String?>? track;
      if (widget.recording case final recording?) {
        bool running() =>
            !recording.library.closed &&
            !recording.ride.saved &&
            recording.library.active == recording.ride.journal;
        if (!running()) return;
        final plan = await chooseRideDestination(
          context,
          ride: recording.ride,
          fixes: widget.privateGps!,
        );
        if (plan == null || !mounted || !_canOpen || !running()) return;
        title = plan.title;
        track = compute(prepareReplay, plan.route);
      } else {
        track = _map.currentState?.preparedTrack;
      }
      if (track == null || !mounted) return;
      final profile =
          widget.personalRide?.cycle ??
          (widget.stage.activity != 'moto' &&
                  _session != null &&
                  widget.eventId > 0
              ? await selectedCycle(
                  _session,
                  widget.stage.activity,
                  widget.eventId,
                )
              : null);
      if (!mounted || !_canOpen) return;
      final finished = await openGuidance(
        context,
        initialStop: initialStop,
        title: title,
        track: track,
        positions: widget.privateGps,
        crew: widget.people?.crew,
        ride: widget.personalRide,
        activity: widget.stage.activity,
        kph: profile?.kph,
        eventId: widget.eventId,
        stepId: widget.stage.stepId,
        pauses: widget.stage.pauses,
        onlineMap: !_failed,
        onGroup: widget.people == null ? null : _openGroup,
      );
      if (mounted &&
          (finished || widget.personalRide?.saved == true) &&
          ModalRoute.isCurrentOf(context) == true) {
        Navigator.of(context).pop();
      }
    } finally {
      _choosing = false;
    }
  }

  Future<void> _openFuel() async {
    if (widget.stage.activity != 'moto') return;
    final map = _map.currentState;
    final version = _version;
    final progress = await map?.liveProgress();
    if (!mounted ||
        !_active ||
        _version != version ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final stop = await FuelButton.open(
      context,
      startGuidance: !widget.stage.free,
      track: widget.stage.free ? null : map?.preparedTrack,
      title: widget.stage.title,
      along: !widget.stage.free,
      progress: progress,
      stepId: widget.stage.stepId,
      privateGps: widget.privateGps,
    );
    if (stop != null && mounted) {
      // Wait until this route is current again after closing the station.
      await WidgetsBinding.instance.endOfFrame;
      if (_canOpen && _map.currentState == map) await _guide(initialStop: stop);
    }
  }

  void _action(String action) {
    if (!_active && action != 'radar-off') return;
    switch (action) {
      case 'radar-on':
      case 'radar-off':
        _radarEnabled = action == 'radar-on';
        _radar.active = _radarEnabled && _active;
      case 'leave':
        Navigator.of(context).maybePop();
      case 'retry':
        unawaited(_locate(ask: true));
      case 'guide':
        unawaited(_guide());
      case 'group':
        unawaited(_openGroup());
      case 'fuel':
        unawaited(_openFuel());
    }
  }

  @override
  void dispose() {
    widget.recording?.library.removeListener(_syncRecording);
    WidgetsBinding.instance.removeObserver(this);
    _refresh?.cancel();
    _radar.dispose();
    _gps?.cancel();
    if (_running) unawaited(_awake(false));
    widget.people?.crew?.endRide();
    _fuel?.close();
    super.dispose();
  }

  Widget? get _banner {
    final watch = widget.people?.crew;
    return watch == null ? null : CrewBanner(watch: watch);
  }

  @override
  Widget build(BuildContext context) {
    final recording = widget.recording;
    if (recording != null && (_failed || !RideMap.supported)) {
      return FreeRideFallback(
        library: recording.library,
        ride: recording.ride,
        onGuide: _guide,
        onRetry: !RideMap.supported
            ? null
            : () => setState(() {
                _failed = false;
                _ready = false;
              }),
      );
    }
    final fallbackTrack = _failed ? _map.currentState?.preparedTrack : null;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ?_banner,
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RideMap(
                    key: _map,
                    fileUrl: widget.privateGps == null
                        ? widget.stage.file
                        : null,
                    localGeoJson: widget.stage.localGeoJson,
                    title: widget.stage.title,
                    event: true,
                    live: widget.stage,
                    positions: widget.people,
                    onLiveAction: _action,
                    onFuelRoute:
                        widget.stage.free || widget.stage.activity != 'moto'
                        ? null
                        : _route,
                    onReady: () {
                      setState(() {
                        _failed = false;
                        _ready = true;
                      });
                      _sync();
                    },
                    onFallback: () {
                      _radarEnabled = false;
                      setState(() => _failed = true);
                      _sync();
                    },
                  ),
                  if (!_ready || _failed)
                    Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: IconButton.filled(
                          tooltip: 'Retour à la sortie',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      ),
                    ),
                  if (!_ready && !_failed)
                    const Center(child: CircularProgressIndicator()),
                  if (fallbackTrack != null)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: FutureBuilder<String?>(
                        future: fallbackTrack,
                        builder: (context, snapshot) => snapshot.hasData
                            ? FilledButton.icon(
                                onPressed: _guide,
                                icon: const Icon(Icons.navigation_rounded),
                                label: const Text('Guidage'),
                              )
                            : const SizedBox.shrink(),
                      ),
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
