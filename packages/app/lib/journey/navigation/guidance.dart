import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:hollybike/season/training/training_run.dart';
import 'package:hollybike/season/training/guide_workout.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/auto/auto_crew.dart';
import 'package:hollybike/auto/auto_coordination.dart';
import 'package:hollybike/auto/auto_rescue.dart';
import 'package:hollybike/auto/auto_fuel.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/coordination_page.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/fuel/fuel_selection.dart';
import 'package:hollybike/journey/conditions/passage.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/offline/guide_pack.dart';
import 'package:hollybike/offline/rescue/network.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:hollybike/positions/background/ride_service.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/notification/permission.dart';
import 'package:permission_handler/permission_handler.dart';

import 'guide_audio.dart';
import 'guide_conditions.dart';
import 'guide_details.dart';
import 'guide_detour.dart';
import 'guide_exit.dart';
import 'guide_fuel.dart';
import 'guide_notification.dart';
import 'guide_panel.dart';
import 'guide_preferences.dart';
import 'guide_route.dart';
import 'guide_scene.dart';
import 'guide_session.dart';

(GuideRoute, String) _read((String, List<int>?, int?, String, double?) input) {
  final track = jsonDecode(input.$1) as Map;
  if (input.$4 != 'moto') track['activity'] = input.$4;
  if (input.$5 != null) track['kph'] = input.$5;
  track['schedule'] = stageSchedule(track['schedule'], input.$2);
  final route = GuideRoute.read(track);
  return (route, GuideFuel.scope(route, input.$3));
}

String _fuelTrack(GuideRoute route) => jsonEncode({
  'points': [
    for (final (i, point) in route.path.indexed)
      [point.x, point.y, route.distances[i]],
  ],
});

GuideRoute _readLink(Map<String, dynamic> response) {
  final raw = jsonEncode({
    'type': 'Feature',
    'geometry': {'type': 'LineString', 'coordinates': response['shape']},
    'properties': {'junctions': response['junctions']},
  });
  final link = jsonDecode(prepareReplay(raw)) as Map;
  link['activity'] = response['activity'];
  link['kph'] = response['kph'];
  // Preserve the calculated travel time for the ETA while this connection
  // is active. The original route keeps its own stops and timetable.
  final seconds = response['seconds'];
  if (seconds is int && seconds > 0) {
    link['schedule'] = [
      {'meters': link['points'].last[2], 'arrival': seconds, 'kind': 'via'},
    ];
  }
  return GuideRoute.read(link, connector: true);
}

Future<bool> _authorize(bool ask) async {
  if (await Permission.notification.isGranted) return true;
  return ask && (await NotificationAccess.request()).isGranted;
}

/// A recreated Activity can rejoin only the authenticated session which
/// started the service. No route is rebuilt from launch-intent extras.
Future<void> restoreGuidance(BuildContext context) async {
  if (!Platform.isAndroid) return;
  final auth = context.read<AuthBloc>();
  final session = auth.state.authSession?.key;
  final library = context.read<OfflineLibrary?>();
  if (session == null || library == null || library.session != session) return;
  final account = accountFolder(session);
  await library.initialized;
  final info = await RideService.lookup('peekGuide', account);
  final id = info?['id'];
  bool current() => !library.closed && auth.state.authSession?.key == session;
  if (id is! String || !current() || !context.mounted) return;
  final service = RideService((_) {});
  AutoCrew? crew;
  try {
    final transfer = await service.rejoin(id, account);
    if (transfer == null || !current() || !context.mounted) return;
    final restored = GuideTransfer.restore(transfer);
    final solo = library.personal;
    final soloId = transfer['solo'];
    final event = transfer['event'] as int?;
    final step = transfer['step'] as int?;
    final recording = GuideRecording(
      library,
      gps: context.read<MyPositionBloc?>(),
      ride: soloId != null && solo?.id == soloId ? solo : null,
      eventId: event,
      stepId: step,
      regrouping: transfer['regrouping'] == true,
    );
    // Only re-enable route services that were available before detach.
    // In particular a downloaded ride must stay fully offline.
    final client = transfer['network'] == true
        ? context.read<DioClient?>()
        : null;
    crew = client == null
        ? null
        : AutoCrew.restore(client, session, transfer, restored.original);
    final preferences = FuelPreferences.current(context);
    final fuelKey = GuideFuel.scope(restored.original, step);
    final nav = Navigator.of(context);
    final origin = ModalRoute.of(context);
    await nav.push<bool>(
      MaterialPageRoute(
        builder: (_) => BlocListener<AuthBloc, AuthState>(
          bloc: auth,
          listenWhen: (_, state) => state.authSession?.key != session,
          listener: (_, _) {
            nav.popUntil((r) => r == origin || r.isFirst);
          },
          child: GuidancePage(
            title: transfer['title'] as String? ?? 'Guidage GPS',
            route: restored.original,
            crew: crew,
            onGroup: crew != null && event != null
                ? () => CoordinationPage.open(context, event, crew!.self)
                : null,
            onFuel: restored.original.cycling || client == null
                ? null
                : (tool, progress) => FuelButton.open(
                    tool,
                    guidance: true,
                    track: compute(_fuelTrack, restored.original),
                    title: transfer['title'] as String?,
                    along: true,
                    progress: progress,
                    stepId: step,
                    privateGps: library.active == null
                        ? null
                        : library.localPositions,
                  ),
            readFuel: restored.original.cycling || preferences == null
                ? null
                : () async => GuideFuel.read(
                    await preferences.read(),
                    fuelKey,
                    DateTime.now().millisecondsSinceEpoch,
                  ),
            recording: recording,
            options: GuideOptions.read(transfer['options']),
            authorize: _authorize,
            onlineMap: transfer['online'] == true,
            positions: library.active == null ? null : library.localPositions,
            router: client == null
                ? null
                : () => RoadbookService(client, session, 0, null),
            conditions: client == null
                ? null
                : () => GuideConditionsService(
                    RoadbookService(client, session, 0, null),
                  ),
            saved: GuidePack.resolve(
              library,
              session,
              event,
              step,
              route: restored.original,
            ),
            identity: {
              for (final k in const [
                'account',
                'title',
                'event',
                'step',
                'solo',
                'regrouping',
                'variant',
                'online',
                'network',
                'crewEnabled',
                'crewSelf',
                'weather',
                'autoReturn',
                'announcements',
              ])
                k: transfer[k],
            },
            restored: (
              session: restored,
              service: service,
              voice: transfer['voice'] == true,
              confirm: transfer['confirm'] == true,
            ),
          ),
        ),
      ),
    );
  } catch (_) {
    if (context.mounted && current()) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            'Impossible de reprendre le guidage. Vérifiez le trajet.',
          ),
        ),
      );
    }
  } finally {
    crew?.dispose();
    service.stop();
  }
}

/// True only if the rider chose to end the recording and it was saved.
Future<bool> openGuidance(
  BuildContext context, {
  required String title,
  required Future<String?> track,
  Stream<Position>? positions,
  bool offline = false,
  GuidePack? saved,
  CrewWatch? crew,
  int? branchMember,
  List<int>? pauses,
  SoloRide? ride,
  int? eventId,
  int? stepId,
  String activity = 'moto',
  double? kph,
  bool regrouping = false,
  bool variant = false,
  bool onlineMap = true,
  FuelSelection? initialStop,
  TrainingRun? training,
  VoidCallback? onGroup,
  VoidCallback? onArrival,
}) async {
  final auth = context.read<AuthBloc>();
  final session = auth.state.authSession?.key;
  final origin = ModalRoute.of(context);
  final nav = Navigator.of(context);
  if (session == null) return false;
  final library = context.read<OfflineLibrary?>();
  final recording =
      training != null || library == null || library.session != session
      ? null
      : GuideRecording(
          library,
          gps: context.read<MyPositionBloc?>(),
          ride: ride,
          eventId: eventId,
          stepId: stepId,
          regrouping: regrouping,
        );
  late final GuideRoute route;
  late final String fuelKey;
  GuideDetour? detour;
  try {
    final raw = await track;
    if (raw == null) throw const FormatException();
    (route, fuelKey) = await compute(_read, (
      raw,
      pauses,
      stepId,
      activity,
      kph,
    ));
    if (route.cycling && initialStop != null) throw const FormatException();
    if (!offline && initialStop != null) {
      detour = await compute(GuideDetour.prepare, (route, initialStop));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            initialStop == null ? 'Tracé indisponible pour le guidage.' : 'Détour incompatible avec ce tracé. Choisissez une autre station.',
          ),
        ),
      );
    }
    return false;
  }
  final options = await readGuideOptions();
  if (!context.mounted ||
      auth.state.authSession?.key != session ||
      library?.closed == true ||
      context.read<OfflineLibrary?>() != library ||
      origin?.isCurrent != true) {
    return false;
  }
  final stream =
      positions ?? (library?.active == null ? null : library!.localPositions);
  final client = context.read<DioClient>();
  final preferences = FuelPreferences.current(context);
  final localPack = GuidePack.resolve(
    library,
    session,
    eventId,
    stepId,
    requested: saved,
    route: route,
  );
  // A branch can be launched directly from the timetable, without a Ride
  // dashboard to own its roster. Never duplicate a running observer.
  final branchCrew = crew == null && branchMember != null && !offline
      ? AutoCrew.restore(client, session, {
          'network': true,
          'crewEnabled': true,
          'crewSelf': branchMember,
          'event': eventId,
          'account': accountFolder(session),
          'variant': variant,
        }, route)
      : null;
  var openEvent = false;
  final guidance = nav.push<bool>(
    MaterialPageRoute(
      builder: (page) => BlocListener<AuthBloc, AuthState>(
        bloc: auth,
        listenWhen: (_, state) => state.authSession?.key != session,
        listener: (_, _) {
          if (origin?.isActive == true) nav.popUntil((r) => r == origin);
        },
        child: GuidancePage(
          saved: localPack,
          training: training,
          initialStop: detour,
          identity: {
            'account': accountFolder(session),
            'title': title,
            'event': ?eventId,
            'step': ?stepId,
            'solo': ?ride?.id,
            'returnDeadline': ?ride?.plan?.analysis?['deadline'],
            'returnPause': ?ride?.plan?.analysis?['pause'],
            'returnMargin': ?ride?.plan?.analysis?['margin'],
            'regrouping': regrouping,
            'variant': variant,
            'network': !offline,
            if (route.cycling) 'activity': route.activity,
          },
          title: title,
          onArrival: onArrival == null
              ? null
              : () {
                  openEvent = true;
                  nav.pop();
                },
          options: options,
          authorize: Platform.isAndroid ? _authorize : null,
          crew: offline ? null : crew ?? branchCrew,
          onGroup: offline
              ? null
              : onGroup ??
                    (eventId != null && branchMember != null
                        ? () => CoordinationPage.open(
                            context,
                            eventId,
                            branchMember,
                          )
                        : null),
          onlineMap: !offline && onlineMap,
          conditions: offline
              ? null
              : () => GuideConditionsService(
                  RoadbookService(client, session, 0, null),
                ),
          readFuel: route.cycling || preferences == null
              ? null
              : () async => GuideFuel.read(
                  await preferences.read(),
                  fuelKey,
                  DateTime.now().millisecondsSinceEpoch,
                ),
          onFuel: route.cycling || offline
              ? null
              : (tool, progress) => FuelButton.open(
                  tool,
                  guidance: true,
                  track: track,
                  title: title,
                  along: true,
                  progress: progress,
                  stepId: stepId,
                  privateGps: positions,
                ),
          route: route,
          positions: stream,
          recording: recording,
          router: offline
              ? null
              : () => RoadbookService(client, session, 0, null),
        ),
      ),
    ),
  );
  final finished = await guidance.whenComplete(() => branchCrew?.dispose());
  if (openEvent &&
      context.mounted &&
      auth.state.authSession?.key == session &&
      origin?.isCurrent == true) {
    onArrival?.call();
  }
  return finished == true;
}

class GuidancePage extends StatefulWidget {
  final TrainingRun? training;
  final GuidePack? saved;
  final GuideDetour? initialStop;
  final Map<String, Object?>? identity;
  final ({GuideSession session, RideService service, bool voice, bool confirm})?
  restored;
  final String title;
  final CrewWatch? crew;
  final GuideConditionsSource Function()? conditions;
  final VoidCallback? onGroup, onArrival;
  final Future<FuelSelection?> Function(BuildContext, double?)? onFuel;
  final Future<GuideFuel?> Function()? readFuel;
  final bool onlineMap;
  final GuideOptions options;
  final Future<bool> Function(bool ask)? authorize;
  final DateTime Function() clock;
  final GuideRoute route;
  final Stream<Position>? positions;
  final GuideRecording? recording;
  final RoadbookService Function()? router;
  const GuidancePage({
    super.key,
    this.training,
    this.saved,
    this.initialStop,
    this.identity,
    this.restored,
    required this.title,
    required this.route,
    this.positions,
    this.recording,
    this.crew,
    this.conditions,
    this.onGroup,
    this.onArrival,
    this.onFuel,
    this.readFuel,
    this.onlineMap = false,
    this.options = const GuideOptions(),
    this.authorize,
    this.clock = DateTime.now,
    this.router,
  });
  @override
  State<GuidancePage> createState() => _GuidancePageState();
}

class _GuidancePageState extends State<GuidancePage>
    with WidgetsBindingObserver {
  static const _voice = MethodChannel('com.hollybike/guidance');
  static const _display = MethodChannel('com.hollybike/ride_display');
  late final GuideSession _session =
      widget.restored?.session ??
      (GuideSession(widget.route)
        ..returnDeadline = widget.identity?['returnDeadline'] as int?
        ..returnMargin = widget.identity?['returnMargin'] as int? ?? 0
        ..pauseMillis = (widget.identity?['returnPause'] as int? ?? 0) * 60000);
  bool _autoReturn = false, _mapUnavailable = false;
  RoadbookService? _router;
  var _announcements = GuideAnnouncements();
  late GuideOptions _options = widget.options;
  late final _service = widget.restored?.service ?? RideService(_action);
  GuideTransfer _transfer = GuideTransfer();
  Map<String, Object?>? _checkpoint({bool initial = false}) {
    final identity = widget.identity;
    if (identity == null) return null;
    if (initial) _transfer = GuideTransfer();
    return {
      if (initial) ...identity,
      if (initial && widget.saved?.available == true)
        'localPack': widget.saved!.pack.dir.uri.pathSegments.lastWhere(
          (s) => s.isNotEmpty,
        ),
      if (initial) 'crewEnabled': widget.crew != null,
      if (initial) 'crewSelf': ?widget.crew?.self,
      if (initial && identity['network'] == false && _options.autoMap)
        ...?widget.saved?.projectedTiles,
      'online': _map,
      'weather': _weather,
      'autoReturn': _autoReturn,
      ..._transfer.save(_session, _options, _speaking),
      'announcements': _announcements.checkpoint(now),
    };
  }

  Maneuver? _vibrated;
  bool _resuming = false, _pendingExit = false;
  final _frames = GuideNotificationFrames();
  bool _ended = false, _askedNotifications = false, _localEnded = false;
  Future<bool>? _authorizing;
  String? _backgroundIssue, _audioIssue;
  final _detailsMessenger = GlobalKey<ScaffoldMessengerState>();
  Timer? _finish, _feedbackTimer;
  ({String message, String? returnLabel})? _notice;
  bool get _visible => _current && _foreground;

  late bool _map = widget.onlineMap;
  GuideSection? _focus;
  bool _details = false, _weather = false, _radar = false;
  bool _exiting = false, _saving = false;
  String? _saveError;
  GuideConditions? _report;
  GuideFuel? _fuel;
  GuideDetour? _pendingStop;
  Timer? _stopTimeout;

  void _resolveStop({bool expired = false}) {
    final stop = _pendingStop;
    if (stop == null) return;
    if (!expired &&
        !_session.arrived &&
        !_session.moving &&
        !_session.canAddStop(now)) {
      return;
    }
    _pendingStop = null;
    _stopTimeout?.cancel();
    if (!expired &&
        _visible &&
        _active &&
        _issue == null &&
        _session.addStop(stop, now)) {
      _routeChanged();
      _feedback(
        'Pause essence ajoutée',
        returnLabel: stop.selection.returnLabel,
      );
    } else {
      _feedback(
        'Pause non ajoutée. Arrêtez-vous sur le tracé avec un GPS précis.',
      );
    }
  }

  GuideConditionsSource? _request;
  GuideRoute? _requestedRoute;
  double _requestedAt = 0;
  int _nextAttempt = 0;
  bool get _locked => _session.controlsLocked(now);

  // Keep the guidance route current while a stopped rider looks at a
  // forecast, station or confirmation. A moving fix removes the entire tool,
  // including subpages, without popping any route belonging to the caller.
  GlobalKey? _tool;
  void _openTool(Future<void> Function(BuildContext) open) {
    if (_tool != null || _locked || !_visible || !_active || _exiting) return;
    final key = GlobalKey();
    setState(() => _tool = key);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final anchor = key.currentContext;
      if (!mounted || _tool != key || anchor == null) return;
      try {
        await open(anchor);
      } finally {
        if (mounted && _tool == key) setState(() => _tool = null);
      }
    });
  }

  void _passage(GuideHazard hazard) {
    final route = _session.current;
    final at = _session.at + hazard.distance;
    _openTool(
      (tool) => openGuidePassage(tool, hazard: hazard, route: route, at: at),
    );
  }

  Future<void> _stations(BuildContext tool) async {
    final progress = _issue == null && _session.canAddStop(now)
        ? _session.at
        : null;
    final choice = await widget.onFuel!(tool, progress);
    if (!mounted || !tool.mounted || _tool?.currentContext != tool) return;
    unawaited(_readFuel(_revision));
    if (choice == null || progress == null) return;
    try {
      final stop = await compute(GuideDetour.prepare, (
        _session.original,
        choice,
      ));
      if (!mounted || !tool.mounted || _tool?.currentContext != tool) return;
      if (!_active ||
          !_visible ||
          _issue != null ||
          !_session.addStop(stop, now)) {
        _feedback('Position modifiée ou imprécise. Le trajet reste inchangé.');
        return;
      }
      _routeChanged();
      _feedback('Pause essence ajoutée', returnLabel: choice.returnLabel);
    } catch (error) {
      if (mounted && tool.mounted && _tool?.currentContext == tool) {
        _feedback(
          error is FormatException
              ? error.message
              : 'Détour indisponible. Le trajet reste inchangé.',
        );
      }
    }
  }

  void _routeChanged() {
    _closeRouter();
    _report = null;
    _refresh();
    unawaited(_conditions(force: true));
  }

  void _removeStop() {
    if (!_active || !_visible || !_session.removeStop()) return;
    _routeChanged();
    _feedback('Pause annulée · Trajet initial rétabli');
  }

  GuideScene _scene({bool pins = false}) => GuideScene.read(
    _session,
    now,
    includePins: pins,
    gpsLost: _issue != null || !_active,
    crew: _active ? widget.crew : null,
    conditions: _report,
    fuel: _fuel,
    weatherEnabled: _weather,
    loading: _request != null,
  );

  Map<String, Object?>? _frame({
    bool force = false,
    GuideScene? scene,
    void Function(Map<String, Object?>)? onMapOnly,
  }) {
    _frames.project(_service.projecting);
    return _frames.next(
      _session,
      scene ?? _scene(),
      now,
      issue: _issue,
      audioIssue: _audioIssue,
      voice: _speaking,
      discreet: _options.discreet,
      autoMap: _options.autoMap,
      online: _map,
      onMapOnly: onMapOnly,
      force: force,
    );
  }

  int _lastCheckpoint = 0;

  bool _trainingQuiet(GuideScene? scene) {
    final speed = _session.fix?.speed ?? 0;
    return !_visible ||
        !_session.fresh(now) ||
        _session.uncertainGps ||
        _session.off ||
        _session.wrongWay ||
        _session.arrived ||
        _session.until <= (speed.isFinite ? (speed * 12).clamp(50, 480) : 50) ||
        (scene?.alerts.isNotEmpty ?? false);
  }

  void _refresh({GuideScene? scene, bool spoken = false}) {
    if (!mounted || !_active) return;
    widget.training?.guidance(now, quiet: spoken || _trainingQuiet(scene));
    if (_visible) setState(() {});
    if (_service.active) {
      Map<String, Object?>? auto;
      final data = _frame(scene: scene, onMapOnly: (value) => auto = value);
      // Hand over progress even on a long straight where the same card
      // remains visible. Spoken cues must be remembered immediately.
      final fix = _session.fix?.time;
      if (data != null ||
          widget.identity != null &&
              (spoken || fix != null && fix - _lastCheckpoint >= 3000)) {
        _lastCheckpoint = fix ?? 0;
        unawaited(_service.update(data, transfer: _checkpoint(), auto: auto));
      } else if (auto != null) {
        unawaited(_service.update(null, auto: auto));
      }
    }
  }

  void _requestNotificationExit() {
    if (!_active ||
        _exiting ||
        !_visible ||
        _issue != null ||
        !_session.fresh(now) ||
        _session.uncertainGps ||
        _session.fix!.speed < 0 ||
        _session.moving) {
      return;
    }
    _requestExit();
  }

  void _stopFromAuto() {
    // The host can withdraw navigation focus even when the phone is locked.
    // End only this guidance route. Never finish the independent GPS journal
    // or accidentally pop a route that covered the guide in the meantime.
    _ended = true;
    _finish?.cancel();
    if (!_active) _detach();
    _sync();
    final route = ModalRoute.of(context);
    if (route != null && route.isActive && !route.isFirst) {
      Navigator.of(context).removeRoute(route);
    }
  }

  final _autoSignal = AutoSignal();
  final _coordination = AutoCoordination();
  final _autoRescue = AutoRescue();
  AutoFuel? _autoFuel;
  Record? _lastFuelState;
  void _publishFuel({bool force = false}) {
    if (_session.original.cycling ||
        !_active ||
        !mounted ||
        !_service.projecting ||
        !_options.autoMap) {
      return;
    }
    final source = _autoFuel ??= AutoFuel(
      session: _session,
      data: widget.identity ?? const {},
      changed: (changed) {
        if (!mounted || !_active || !_service.projecting) return;
        if (changed) {
          _routeChanged();
          _saveChoices();
        }
        _publishFuel(force: true);
      },
    );
    final state = source.state;
    final key = (
      state['active'],
      state['canAdd'],
      state['canCancel'],
      (state['stations'] as List).length,
    );
    if (!force && _lastFuelState == key) return;
    _lastFuelState = key;
    unawaited(_service.update(null, fuel: state));
  }

  Future<void> _signalGroup(String command) async {
    final feedback = await _autoSignal.send(
      widget.crew,
      command,
      _session,
      now,
    );
    if (mounted && _active && _service.projecting) {
      await _service.update(null, groupFeedback: feedback);
    }
  }

  void _action(String action) {
    if (!_active || !mounted || _ended) return;
    if (_service.projecting && _options.autoMap) {
      if (action.startsWith('autoLocal')) {
        unawaited(
          _autoRescue.run(
            action,
            identity: widget.identity ?? const {},
            guide: _session,
            now: () => now,
            stopped: () =>
                mounted &&
                _active &&
                _service.projecting &&
                _options.autoMap &&
                _issue == null &&
                _autoSignal.stopped(_session, now),
            send: (state) => unawaited(_service.update(null, rescue: state)),
            launched: () {
              _autoFuel?.reset();
              _announcements = GuideAnnouncements();
              _routeChanged();
              unawaited(
                _service.update(_frame(force: true), transfer: _checkpoint()),
              );
              _publishFuel(force: true);
            },
          ),
        );
        return;
      }
      if (action.startsWith('autoDay')) {
        unawaited(
          _coordination.run(
            action,
            crew: widget.crew,
            identity: widget.identity ?? const {},
            guide: _session,
            stopped: () =>
                mounted &&
                _active &&
                _service.projecting &&
                _options.autoMap &&
                _issue == null &&
                _autoSignal.stopped(_session, now),
            send: (state) =>
                unawaited(_service.update(null, coordination: state)),
            launch: (route, version) {
              if (!_session.followPlan(route, version, now)) return false;
              _autoFuel?.reset();
              _announcements = GuideAnnouncements();
              _routeChanged();
              unawaited(
                _service.update(_frame(force: true), transfer: _checkpoint()),
              );
              _publishFuel(force: true);
              return true;
            },
          ),
        );
        return;
      }
      if (action.startsWith('autoFuel')) {
        _publishFuel();
        unawaited(_autoFuel?.action(action));
        return;
      }
      if (action.startsWith('autoSignal:')) {
        unawaited(_signalGroup(action));
        return;
      }
      if (action == 'autoWeather' && widget.conditions != null) {
        _setWeather(!_weather, projected: true);
        return;
      }
    }
    switch (action) {
      case 'autoOn':
        _refresh();
        _publishFuel(force: true);
      case 'autoOff':
        _coordination.close();
        _autoRescue.close();
        _autoFuel?.reset();
        _lastFuelState = null;
        _frames.project(false);
      case 'autoStop':
        _stopFromAuto();
      case 'voice':
        unawaited(_toggleVoice());
      case 'repeat':
        unawaited(_repeat());
      case 'map':
        setState(() {
          _details = false;
          _tool = null;
        });
      case 'confirmEnd':
        if (_visible && !_exiting) {
          _requestNotificationExit();
        } else if (!_visible) {
          _pendingExit = true;
        }
      case 'expired':
        final shared = _service.shared;
        _detach();
        _backgroundUnavailable();
        _sync();
        if (_active && shared) _restartLocation();
      case 'standalone':
      case 'shared':
        if (widget.positions == null || _localEnded) {
          _restartLocation();
        }
    }
  }

  void _detach() {
    _autoFuel?.reset();
    _lastFuelState = null;
    _service.stop();
    widget.crew?.guidance(false);
  }

  void _backgroundUnavailable() {
    if (_backgroundIssue != null) return;
    _backgroundIssue = 'Guidage limité à l’écran ouvert. Vérifiez les notifications et la localisation dans les réglages Android.';
    if (_visible) _feedback(_backgroundIssue!);
    _refresh();
  }

  Future<void> _attach(int version) async {
    final authorize = widget.authorize;
    if (authorize == null ||
        !_options.background ||
        _service.active ||
        !_visible ||
        !_valid(version) ||
        _session.arrived) {
      return;
    }
    bool granted;
    try {
      final allow = _authorizing ??= authorize(!_askedNotifications);
      _askedNotifications = true;
      granted = await allow;
    } catch (_) {
      granted = false;
    } finally {
      _authorizing = null;
    }
    if (!_valid(version) || !_visible) return;
    final attached =
        granted &&
        await _service.start(
          _frame(force: true)!,
          transfer: _checkpoint(initial: true),
        );
    if (!_valid(version)) return;
    if (!attached) {
      _backgroundUnavailable();
      return;
    }
    _backgroundIssue = null;
    widget.crew?.guidance(true);
    _refresh();
  }

  Future<void> _setOptions(GuideOptions options) async {
    if (!_active || !_visible || _locked) return;
    final changed = _options.background != options.background;
    final soundChanged =
        _options.alertsOnly != options.alertsOnly ||
        GuideSound.values.any(
          (sound) => _options.allows(sound) != options.allows(sound),
        );
    final projectionChanged = _options.autoMap != options.autoMap;
    _options = options;
    if (projectionChanged && !options.autoMap) {
      _autoFuel?.reset();
      _lastFuelState = null;
    }
    if ((soundChanged || projectionChanged) && _service.active) {
      unawaited(_service.update(_frame(force: true)!, transfer: _checkpoint()));
    }
    if (projectionChanged && options.autoMap) _publishFuel(force: true);
    if (changed) {
      _backgroundIssue = null;
      _askedNotifications = false;
      if (!options.background) _detach();
      _restartLocation(attach: true);
    }
    _refresh();
    unawaited(_awake(options.keepAwake));
    await saveGuideOptions(options);
  }

  // Returning from the station finder can change the stored tank reading.
  Future<void> _readFuel(int version) async {
    final read = widget.readFuel;
    if (read == null) return;
    GuideFuel? fuel;
    try {
      fuel = await read();
    } catch (_) {
      // The preference store is optional for guidance.
    }
    if (_valid(version)) {
      if (fuel != null && _fuel != null && fuel.newerThan(_fuel!)) {
        _session.resetFuelDistance();
      }
      _fuel = fuel;
      _refresh();
    }
  }

  void _cancelRequest() {
    _request?.close();
    _request = null;
    _requestedRoute = null;
  }

  Future<void> _conditions({bool force = false}) async {
    final create = widget.conditions;
    if (!_active || create == null || _session.arrived) return;
    final route = _session.current;
    final changed = _requestedRoute != null && _requestedRoute != route;
    if (!force && !changed) {
      if (_request != null) return;
      if (now < _nextAttempt &&
          (_report == null || _report!.isCurrent(_session, now))) {
        return;
      }
      // An interrupted opt-in request may leave a fresh traffic-only report.
      if (_report != null &&
          _report!.weatherEnabled == _weather &&
          !_report!.refreshDue(_session, now)) {
        return;
      }
    }
    _cancelRequest();
    final source = _request = create();
    _requestedRoute = route;
    _requestedAt = _session.at;
    _nextAttempt = now + 60000;
    try {
      final result = await source.load(_session, now, weather: _weather);
      if (mounted &&
          _active &&
          source == _request &&
          route == _session.current) {
        _report = result.retaining(_report, _session, now);
      }
    } catch (_) {
      // Keep other inputs and any still-current report usable on timeout.
    } finally {
      if (mounted && source == _request) {
        source.close();
        _request = null;
        _refresh();
      }
    }
  }

  void _crewChanged() {
    _refresh();
  }

  void _saveChoices() {
    if (!_service.active) return;
    final state = _checkpoint();
    if (state != null) unawaited(_service.update(null, transfer: state));
  }

  void _setWeather(bool enabled, {bool projected = false}) {
    if ((!projected && _locked) || !_active) return;
    setState(() => _weather = enabled);
    _refresh();
    _saveChoices();
    unawaited(_conditions(force: true));
  }

  StreamSubscription<Position>? _subscription;
  Timer? _timer;
  bool _active = false,
      _current = false,
      _foreground = true,
      _speaking = false,
      _preparing = false,
      _asked = false;
  Future<LocationPermission>? _permission;
  bool? _sun;
  String? _issue;
  int _revision = 0;
  int _audioRetryAt = 0;
  int get now => widget.clock().millisecondsSinceEpoch;
  bool _valid(int version) => mounted && _active && version == _revision;

  @override
  void initState() {
    super.initState();
    _pendingStop = widget.initialStop;
    if (_pendingStop != null) {
      _stopTimeout = Timer(
        const Duration(seconds: 30),
        () => _resolveStop(expired: true),
      );
    }
    WidgetsBinding.instance.addObserver(this);
    widget.crew?.addListener(_crewChanged);
    if (widget.restored case final restored?) {
      _service.action = _action;
      widget.crew?.guidance(true);
      _speaking = restored.voice;
      _autoReturn =
          widget.router != null && widget.identity?['autoReturn'] == true;
      _weather =
          widget.conditions != null && widget.identity?['weather'] == true;
      if (widget.identity?['announcements'] case final Map data) {
        _announcements.restore(data, now);
      }
      _pendingExit = restored.confirm;
      _resuming = true;
    }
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
    if (_foreground == (state == AppLifecycleState.resumed)) return;
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground && !_saving) _exiting = false;
    _sync();
  }

  Future<bool> _audio(String command) async {
    _audioRetryAt = 0;
    try {
      return await _voice.invokeMethod<bool>(command) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _awake(bool value) async {
    try {
      await _display.invokeMethod<void>('keepAwake', value);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  void _closeRouter() {
    _router?.close();
    _router = null;
  }

  void _sync() {
    if (!_ended && _service.stoppedByAuto) {
      _stopFromAuto();
      return;
    }
    if (_ended || !_visible) {
      _tool = null;
      _clearFeedback();
    }
    final running = !_ended && (_service.active || _current && _foreground);
    if (_pendingExit && _visible) {
      _pendingExit = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _requestNotificationExit();
      });
    }
    if (!running && !_active) return;
    unawaited(_awake(running && _visible && _options.keepAwake));
    if (_active == running) {
      if (!_foreground) _details = false;
      setState(() {});
      return;
    }
    _active = running;
    _revision++;
    _timer?.cancel();
    _subscription?.cancel();
    _subscription = null;
    _closeRouter();
    if (!_resuming) _session.suspend();
    _resuming = false;
    if (!running) {
      _detach();
      _mapUnavailable = false;
      _cancelRequest();
      _nextAttempt = 0;
      _fuel = null;
      unawaited(_audio('stop'));
      setState(() => _details = false);
      return;
    }
    _issue = null;
    if (_service.projecting) {
      _refresh();
      _publishFuel(force: true);
    }
    if (_session.arrived) {
      _finish ??= Timer(const Duration(seconds: 12), () {
        if (!mounted) return;
        _ended = true;
        _sync();
      });
      setState(() {});
      return;
    }
    unawaited(_locate(_revision));
    unawaited(_readFuel(_revision));
    unawaited(_conditions());
    setState(() {});
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_session.arrived) return;
      if (_session.awaitingFix && _issue == null && timer.tick >= 18) {
        _lost('Signal GPS indisponible');
      }
      if (!_session.awaitingFix && !_session.fresh(now) && _issue == null) {
        _lost('Signal GPS perdu');
      }
      if (timer.tick % 5 == 0) unawaited(_conditions());
      // Position expiry cannot depend on another fix arriving.
      if (_visible && widget.crew != null ||
          timer.tick % 5 == 0 && (_report != null || _service.active)) {
        _refresh();
      }
    });
  }

  void _lost(String reason) {
    if (!mounted || !_active || _issue == reason) return;
    _closeRouter();
    _session.suspend();
    unawaited(_audio('stop'));
    _issue = reason;
    _refresh();
  }

  void _restartLocation({bool attach = false, bool ask = false}) {
    _closeRouter();
    _session.cancel();
    unawaited(_locate(++_revision, attach: attach, ask: ask));
  }

  Future<void> _locate(
    int version, {
    bool ask = false,
    bool attach = true,
  }) async {
    try {
      await _subscription?.cancel();
      if (!_valid(version)) return;
      var stream = _service.shared
          ? _service.positions
          : _localEnded
          ? null
          : widget.positions;
      if (stream == null) {
        if (!await Geolocator.isLocationServiceEnabled()) {
          if (!_valid(version)) return;
          _lost('GPS désactivé');
          if (ask && !_locked) await Geolocator.openLocationSettings();
          return;
        }
        if (!_valid(version)) return;
        // Android can pause and resume the page while the permission
        // dialog is still open. Reuse its answer across that transition.
        var permission = await (_permission ?? Geolocator.checkPermission());
        if (!_valid(version)) return;
        if (permission == LocationPermission.denied && (!_asked || ask)) {
          _asked = true;
          try {
            permission = await (_permission ??= Geolocator.requestPermission());
          } finally {
            _permission = null;
          }
        }
        if (!_valid(version)) return;
        if (permission != LocationPermission.always &&
            permission != LocationPermission.whileInUse) {
          _lost('Localisation non autorisée');
          if (ask && !_locked) await Geolocator.openAppSettings();
          return;
        }
      }
      if (attach) await _attach(version);
      if (!_valid(version)) return;
      if (_service.shared) stream = _service.positions;
      stream ??= Geolocator.getPositionStream(
        locationSettings: AndroidSettings(
          forceLocationManager: true,
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
          intervalDuration: const Duration(seconds: 1),
        ),
      );
      _subscription = stream.listen(
        (p) {
          if (!_valid(version)) return;
          final fix = GuideFix(
            Location(p.longitude, p.latitude),
            p.timestamp.millisecondsSinceEpoch,
            p.accuracy,
            p.speed,
            p.heading,
          );
          if (!_session.accept(fix, now)) {
            if (!_session.fresh(now)) _lost('GPS imprécis');
            return;
          }
          _issue = null;
          _resolveStop();
          _autoSignal.accept(_session, now);
          _publishFuel();
          if (_session.moving || _session.arrived) {
            _tool = null;
            _details = false;
            if (_session.moving) _exiting = false;
            if (_notice?.returnLabel != null) _clearFeedback();
          }
          if (_session.arrived) {
            _cancelRequest();
            // Allow time for the arrival prompt, then release guidance only.
            _finish ??= Timer(const Duration(seconds: 12), () {
              if (!mounted) return;
              _ended = true;
              _sync();
            });
          } else if (widget.conditions != null) {
            // The first fix can already be well into a ride. Do not wait
            // for a bulletin centred on the start of the previous section.
            if (_requestedRoute != _session.current) {
              unawaited(_conditions());
            } else if (GuideConditions.needsNewSection(
              _requestedAt,
              _session.at,
            )) {
              unawaited(_conditions(force: true));
            }
          }
          if (_options.vibrate &&
              _session.original.cycling &&
              !_session.off &&
              !_session.wrongWay &&
              !_session.uncertainGps &&
              !_session.approachingStart &&
              !_session.arrived &&
              _session.fresh(now) &&
              _session.next != _vibrated &&
              _session.until < 30) {
            _vibrated = _session.next;
            unawaited(HapticFeedback.heavyImpact());
          }
          final scene = _speaking || _service.active ? _scene() : null;
          var spoken = false;
          if (_speaking && now >= _audioRetryAt) {
            final message = _announcements.next(
              _session,
              scene!,
              now,
              repeatTurn: _audioRetryAt != 0,
              options: _options,
            );
            _audioRetryAt = 0;
            if (message != null) {
              spoken = true;
              unawaited(_say(message, version));
            }
          }
          if (_session.pending == null) _closeRouter();
          if (_autoReturn ||
              _session.automaticLocal && widget.saved?.available == true) {
            final request = _session.request(now);
            if (request != null) {
              final router = _router = _autoReturn ? widget.router!() : null;
              unawaited(_rejoin(router, request, version));
            }
          }
          _refresh(scene: scene, spoken: spoken);
        },
        onError: (_) {
          if (_valid(version)) _lost('GPS indisponible');
        },
        onDone: () {
          if (!_valid(version)) return;
          if (!_localEnded && widget.positions != null && _service.active) {
            _localEnded = true;
            _restartLocation();
          } else {
            _lost('Enregistrement interrompu');
          }
        },
      );
    } catch (_) {
      if (_valid(version)) _lost('GPS indisponible');
    }
  }

  Future<void> _rejoin(
    RoadbookService? service,
    ReturnRequest request,
    int version,
  ) async {
    GuideRoute? link;
    var outside = false;
    try {
      final saved = widget.saved;
      if (saved != null && saved.available) {
        final info = await NetworkInfo.read(saved.pack);
        outside =
            info != null &&
            (!info.cells.contains(cellAt(request.start)) ||
                !info.cells.contains(cellAt(request.end)));
        if (!outside &&
            info != null &&
            _valid(version) &&
            _session.pending == request) {
          link = await localReturn(saved.pack, request, _session.blocked);
          if (!saved.available) link = null;
        }
      }
      // Never send a bypass request to a remote router that cannot honour
      // private exclusions. Remote fallback requires explicit prior opt-in.
      final result =
          service == null ||
              link != null ||
              _session.blocked.isNotEmpty ||
              !_valid(version) ||
              _session.pending != request
          ? const <String, dynamic>{}
          : await service.route(request.body);
      if (result['shape'] is List &&
          _valid(version) &&
          _session.pending == request) {
        if (request.original.cycling && result['cycle'] is! Map) {
          throw const FormatException('Liaison vélo indisponible');
        }
        link = await compute(_readLink, {
          ...result,
          'activity': request.original.activity,
          'kph': request.original.kph,
        });
      }
    } catch (_) {
      // Preserve the original, even on a timeout or malformed response.
    }
    if (!_valid(version) || service != _router) return;
    _closeRouter();
    if (_session.pending != request) return;
    _session.outsideNetwork = outside;
    final installed = _session.install(request, link, now);
    _refresh();
    if (installed) unawaited(_conditions(force: true));
    if (_speaking && installed && !_options.alertsOnly) {
      await _say(
        _announcements.next(_session, _scene(), now, options: _options) ??
            'Liaison vers le tracé',
        version,
      );
    }
  }

  void _toggleRejoin() {
    if (_locked || !_active || widget.router == null) return;
    if (_autoReturn) {
      _closeRouter();
      _session.cancel();
      setState(() => _autoReturn = false);
      _saveChoices();
      return;
    }
    _openTool((tool) async {
      final ok = await showGlassConfirmationDialog(
        context: tool,
        useRootNavigator: false,
        title: 'Activer le retour au tracé ?',
        message: 'Le calcul nécessite une connexion. En cas d’écart confirmé, HollyBike transmettra votre position et un point de retour au calculateur routier via votre serveur. Aucune diffusion au groupe. Ce choix vaut pour ce guidage.',
        confirmLabel: 'Activer',
      );
      if (!mounted ||
          !tool.mounted ||
          _tool?.currentContext != tool ||
          ok != true ||
          _locked ||
          !_visible ||
          !_active) {
        return;
      }
      setState(() => _autoReturn = true);
      _saveChoices();
    });
  }

  Future<void> _say(String text, int version) async {
    Object? result;
    try {
      result = await _voice.invokeMethod<Object>('speak', text);
    } on PlatformException {
      // The visual instructions remain available on a TTS engine failure.
    } on MissingPluginException {
      return;
    }
    if (!_valid(version)) return;
    if (result == true) {
      if (_audioIssue != null) {
        _audioIssue = null;
        _refresh();
      }
      return;
    }
    if (result == 'busy') {
      if (_speaking) _audioRetryAt = now + 5000;
      return;
    }
    _speaking = false;
    _audioIssue = 'Sortie audio indisponible';
    _refresh();
    _feedback('Sortie audio indisponible. Le guidage visuel reste actif.');
  }

  void _clearFeedback() {
    _feedbackTimer?.cancel();
    _notice = null;
  }

  void _feedback(String message, {String? returnLabel}) {
    if (!_visible) return;
    _clearFeedback();
    if (_detailsMessenger.currentState case final messenger? when _details) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    setState(() => _notice = (message: message, returnLabel: returnLabel));
    if (returnLabel != null && MediaQuery.accessibleNavigationOf(context)) {
      return;
    }
    _feedbackTimer = Timer(
      const Duration(seconds: 4),
      () => setState(_clearFeedback),
    );
  }

  // Keep the last moving fix through a short signal loss. Once guidance has
  // released the GPS on arrival, a new stationary fix may never arrive.
  bool get _exitLocked =>
      _session.moving && !_ended && now - _session.fix!.time < 20000;

  void _requestExit() {
    if (!_visible || _saving) return;
    if (_exiting) {
      setState(() => _exiting = false);
      return;
    }
    if (_exitLocked) {
      _feedback('Arrêtez-vous pour quitter le guidage.');
      return;
    }
    setState(() {
      _saveError = null;
      _exiting = true;
    });
    unawaited(widget.recording?.refresh());
  }

  Future<void> _exit({bool finish = false}) async {
    if (!_visible || !_exiting || _exitLocked || _saving) return;
    if (finish) {
      setState(() => _saving = true);
      var saved = false;
      try {
        saved = await widget.recording!.finish(context);
      } catch (_) {
        // A failed save can leave a resumable draft. Stay on this screen.
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (!saved) {
          _saveError = 'Sauvegarde non confirmée. Vérifiez la balade avant de reprendre.';
        }
      });
      if (!_exiting || _exitLocked || !_visible) {
        if (_visible) {
          _feedback(saved ? 'Balade enregistrée.' : _saveError!);
        }
        return;
      }
      if (!saved) return;
    }
    if (ModalRoute.isCurrentOf(context) == true) {
      Navigator.of(context).pop(finish ? true : null);
    }
  }

  Future<void> _repeat() async {
    if (_preparing || !_active || _issue != null || _session.arrived) return;
    final version = _revision;
    if (!_speaking) {
      _preparing = true;
      _refresh();
      final ready = await _audio('prepare');
      if (!mounted) return;
      _preparing = false;
      _audioIssue = ready ? null : 'Voix française indisponible';
      _refresh();
      if (!_valid(version)) return;
      if (!ready) {
        _feedback('Voix française indisponible sur cet appareil.');
        return;
      }
    }
    final message = _announcements.repeat(_session, now);
    if (message != null) await _say(message, version);
  }

  Future<void> _toggleVoice() async {
    if (_preparing) return;
    if (_speaking) {
      _speaking = false;
      _refresh();
      await _audio('stop');
      return;
    }
    _preparing = true;
    _refresh();
    final enabled = await _audio('prepare');
    if (!mounted) return;
    _speaking = enabled;
    _preparing = false;
    _audioIssue = enabled ? null : 'Voix française indisponible';
    _refresh();
    if (!enabled) {
      _feedback(
        'Voix indisponible. Installez une voix française hors connexion dans les réglages Android.',
      );
    } else if (_active) {
      final message = _issue == null && _session.fresh(now)
          ? _announcements.next(
              _session,
              _scene(),
              now,
              repeatTurn: true,
              options: _options,
            )
          : null;
      await _say(message ?? 'Guidage vocal activé', _revision);
    }
  }

  @override
  void dispose() {
    _stopTimeout?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.crew?.removeListener(_crewChanged);
    _finish?.cancel();
    _clearFeedback();
    _coordination.close();
    _autoRescue.close();
    _autoFuel?.dispose();
    _service.dispose();
    widget.crew?.guidance(false);
    _cancelRequest();
    _revision++;
    _timer?.cancel();
    _subscription?.cancel();
    _closeRouter();
    if (_active) unawaited(_awake(false));
    unawaited(_audio('release'));
    super.dispose();
  }

  // The guidance screen can override the app brightness. Reuse its resolved
  // colors across GPS updates and keep the palette out of the service transfer.
  ({Association club, ColorScheme colors})? _guidePalette;

  ColorScheme? _clubColors(bool day) {
    final identity = widget.identity;
    final event = identity?['event'];
    if (event is! int || event <= 0 || identity?['solo'] != null) return null;
    final club = ClubScope.brandedOf(context);
    if (club == null || (day ? club.day : club.night).isEmpty) return null;
    final brightness = day ? Brightness.light : Brightness.dark;
    final cached = _guidePalette;
    if (cached == null ||
        cached.club != club ||
        cached.colors.brightness != brightness) {
      _guidePalette = (
        club: club,
        colors: HollyTheme.forClub(brightness, club).colorScheme,
      );
    }
    return _guidePalette!.colors;
  }

  @override
  Widget build(BuildContext context) {
    final day = _sun ?? (Theme.of(context).brightness == Brightness.light);
    final scene = _scene(pins: _visible);
    Widget? details;
    if (_details && !_locked) {
      void close() {
        if (_tool == null) setState(() => _details = false);
      }

      VoidCallback? action(VoidCallback? callback) => callback == null
          ? null
          : () {
              if (!_active || _locked) return;
              close();
              callback();
            };
      details = GuideDetails(
        focus: _focus,
        saved: widget.saved,
        onlineReturn: widget.router == null
            ? null
            : (request) async {
                if (!_active || _locked || _session.blocked.isNotEmpty) {
                  return null;
                }
                final service = widget.router!();
                try {
                  final result = await service.route(request.body);
                  if (!_active ||
                      _locked ||
                      result['shape'] is! List ||
                      request.original.cycling && result['cycle'] is! Map) {
                    return null;
                  }
                  return await compute(_readLink, {
                    ...result,
                    'activity': request.original.activity,
                    'kph': request.original.kph,
                  });
                } finally {
                  service.close();
                }
              },
        onLocalChange: () {
          if (_active && !_locked) _refresh();
        },
        onLocalRoute: () {
          if (!_active || _locked) return;
          close();
          _routeChanged();
        },
        scene: scene,
        session: _session,
        day: day,
        onClose: close,
        options: _options,
        onOptions: _setOptions,
        onRepeat: _preparing ? null : _repeat,
        backgroundSupported: widget.authorize != null,
        backgroundIssue: _backgroundIssue,
        onlineMap: _map,
        radar: _radar,
        mapUnavailable: _mapUnavailable,
        online: widget.conditions != null,
        onMap: (v) {
          if (_locked || !_active) return;
          setState(() {
            _map = v;
            if (!v) _radar = false;
            _mapUnavailable = false;
          });
          _saveChoices();
          if (_service.projecting) {
            _publishFuel(force: true);
            _refresh();
          }
        },
        onWeather: _setWeather,
        onRadar: (value) {
          if (_locked || !_active || !_map) return;
          setState(() => _radar = value);
        },
        onRefresh: () {
          if (_locked || _request != null) return;
          unawaited(_conditions(force: true));
          setState(() {});
        },
        onPassage: _passage,
        onFuel: action(
          widget.onFuel == null ||
                  _session.detour != null ||
                  _session.planVersion != null
              ? null
              : () => _openTool(_stations),
        ),
        onRemoveStop: action(_removeStop),
        onGroup: action(widget.onGroup),
      );
    }
    void openDetails([GuideSection? section]) {
      if (_locked || !_active || !_visible) return;
      setState(() {
        _focus = section;
        _details = true;
      });
    }

    final notice = _notice;
    final returnLabel = notice?.returnLabel;
    final training = widget.training;
    final quiet = training == null || _trainingQuiet(scene);
    training?.guidance(now, quiet: quiet);
    final panel = GuidePanel(
      cycleSport: _options.cycleSport,
      clubColors: _clubColors(day),
      saved: _current && _session.planVersion == null ? widget.saved : null,
      title: _session.planVersion == null
          ? widget.title
          : 'Plan B · Version ${_session.planVersion}',
      banner: notice == null
          ? training == null || quiet
                ? null
                : GuideWorkout(
                    run: training,
                    locked: () => !mounted || _locked || !_visible,
                    day: day,
                  )
          : GuideFeedbackBanner(
              message: notice.message,
              day: day,
              detail: returnLabel == null ? null : 'Retour au $returnLabel',
              onUndo: returnLabel == null || _locked ? null : _removeStop,
            ),
      scene: scene,
      online: widget.conditions != null,
      onlineMap: _current && _map,
      radar: _radar && _visible && details == null && !_session.arrived,
      mapUnavailable: _mapUnavailable,
      onMapUnavailable: (value) {
        if (mounted && _active && _map && value != _mapUnavailable) {
          setState(() => _mapUnavailable = value);
        }
      },
      onArrival: widget.onArrival == null || _exitLocked
          ? null
          : () {
              if (_visible && _session.arrived && !_exitLocked && !_exiting) {
                widget.onArrival!();
              }
            },
      onDetails: openDetails,
      onSection: openDetails,
      session: _session,
      day: day,
      issue: _issue,
      now: now,
      voice: _speaking,
      preparing: _preparing,
      onVoice: _toggleVoice,
      recalculate: _autoReturn,
      onRecalculate: widget.router == null ? null : _toggleRejoin,
      onSun: () => setState(() => _sun = !day),
      retry: () => _restartLocation(attach: true, ask: true),
    );
    // Keep the map and its tiles while consulting the trip at a standstill.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        // GuideDetails handles its own back action first.
        if (popped) return;
        final anchor = _tool?.currentContext;
        if (anchor != null) {
          final navigator = Navigator.of(anchor);
          if (navigator.canPop()) {
            navigator.maybePop();
          } else {
            setState(() => _tool = null);
          }
        } else if (details == null) {
          _requestExit();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: _exiting || _tool != null,
            child: IndexedStack(
              index: details == null ? 0 : 1,
              sizing: StackFit.expand,
              children: [
                panel,
                if (details != null)
                  ScaffoldMessenger(key: _detailsMessenger, child: details),
              ],
            ),
          ),
          if (_tool case final key?)
            Navigator(
              key: ObjectKey(key),
              onGenerateRoute: (_) => PageRouteBuilder<void>(
                opaque: false,
                pageBuilder: (context, _, _) => SizedBox.shrink(key: key),
              ),
            ),
          if (_exiting)
            GuideExit(
              day: day,
              arrived: _session.arrived,
              recording: widget.recording,
              saving: _saving,
              error: _saveError,
              onCancel: _requestExit,
              onStop: _exit,
              onFinish: () => _exit(finish: true),
            ),
        ],
      ),
    );
  }
}
