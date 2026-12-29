import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_receive_position.dart';
import 'package:http/http.dart' as http;

import 'crew_tracker.dart';
import 'ride_group.dart';

CrewStage _parseStage((String, List<int>?, String) data) =>
    CrewStage.read(data.$1, data.$2, data.$3);

/// One local observer per participating account and event. The roster supplies
/// its existing refreshes; Ride only polls if the roster isn't already doing so.
class CrewWatch extends ChangeNotifier with WidgetsBindingObserver {
  CrewWatch(
    this.api,
    this.self,
    this.currentStage, {
    http.Client? client,
    this.restoredStage,
  }) : _client = client ?? http.Client();
  final CrewStage? restoredStage;
  final RideGroupApi api;
  final int self;
  final RideStage? Function() currentStage;
  final http.Client _client;
  final _tracker = CrewTracker();
  final _elapsed = Stopwatch();
  Timer? _timer, _positionsDue;
  RideGroup? _group;
  int _revision = 0;
  bool _closed = false, _busy = false, _foreground = true, _loading = false;
  bool connected = false;
  int _retry = 0;
  int _stageVersion = 0;
  (int?, int, String)? _stage;
  CrewReport? _report;
  CrewReport? get report => available ? _report : null;
  int get _now => (_group?.now ?? 0) + _elapsed.elapsedMilliseconds;
  bool get available =>
      !_closed &&
      _foreground &&
      _group != null &&
      _elapsed.elapsedMilliseconds <= 35000;
  bool get loading => _loading;

  List<CrewPosition> get positions =>
      available && connected ? _tracker.positions(_group!, _now) : const [];

  /// Declared statuses come from the roster, independently of GPS sharing.
  List<RideMember> get signals {
    if (!available) return const [];
    final group = _group!;
    final now = _now;
    final active =
        group.members
            .where(
              (m) =>
                  m.id != self &&
                  m.ridingGroup == group.me.ridingGroup &&
                  currentSignal(m, now),
            )
            .toList()
          ..sort((a, b) {
            if (a.needsHelp != b.needsHelp) return a.needsHelp ? -1 : 1;
            return b.reported!.compareTo(a.reported!);
          });
    return List<RideMember>.unmodifiable(active);
  }

  bool _dashboard = false, _guiding = false;
  bool get guiding => _guiding;

  // The guidance notification may outlive the visible dashboard, including
  // a direct route to a regrouping point. Keep exactly one roster timer.
  void guidance(bool value) {
    if (_closed || value == _guiding) return;
    _guiding = value;
    if (value) {
      _foreground = true;
      _watch();
    } else {
      if (!_dashboard) _stop();
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        if (_dashboard) _foreground = false;
        invalidate();
      }
    }
  }

  void startRide() {
    _dashboard = true;
    _watch();
  }

  void _watch() {
    if (_closed || _timer != null) return;
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        _guiding ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => tick());
    unawaited(_refresh());
  }

  void endRide() {
    _dashboard = false;
    if (!_guiding) _stop();
  }

  void _stop() {
    _positionsDue?.cancel();
    _positionsDue = null;
    if (_timer == null) return;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _timer = null;
    _foreground = true;
    _revision++;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_guiding) return;
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      unawaited(_refresh());
    } else {
      invalidate();
    }
  }

  Future<void> _refresh() async {
    if (_busy || _closed || !_foreground || _timer == null) return;
    final id = _revision;
    _busy = true;
    try {
      final group = await api.request();
      if (id == _revision) update(group);
    } on GroupSessionChanged {
      if (id == _revision) invalidate();
    } on DioException catch (e) {
      if (id == _revision &&
          const [401, 403, 404].contains(e.response?.statusCode)) {
        invalidate();
      }
    } catch (_) {
      // A missed refresh does not turn stale fixes into a confirmed stop.
    } finally {
      _busy = false;
    }
  }

  void update(RideGroup group) {
    if (_closed || !_foreground) return;
    if (!group.live || group.self != self || group.byId(self) == null) {
      invalidate();
      return;
    }
    if (_group != null && group.now < _group!.now) return;
    if (!available || _group?.me.ridingGroup != group.me.ridingGroup) {
      _tracker.clear();
    }
    _revision++;
    _group = group;
    _elapsed
      ..reset()
      ..start();
    tick();
  }

  void invalidate() {
    if (_closed) return;
    _revision++;
    _group = null;
    _tracker.clear();
    _report = null;
    _clearStage();
    notifyListeners();
  }

  void _clearStage() {
    _stageVersion++;
    _stage = null;
    _tracker.stage = null;
    _loading = false;
    _retry = 0;
  }

  void _syncStage() {
    // When the activity has gone away, the service already holds the
    // authorized stage in memory. Do not fetch it again from a signed URL.
    if (restoredStage != null) {
      _tracker.stage = restoredStage;
      return;
    }
    final stage = currentStage();
    final key = stage == null
        ? null
        : (stage.stepId, stage.journeyId, stage.pauses.toString());
    if (_stage != key) {
      _clearStage();
      _stage = key;
      _tracker.clear();
    }
    if (stage != null &&
        !_loading &&
        _tracker.stage == null &&
        _now >= _retry) {
      _loading = true;
      unawaited(_load(stage, _stageVersion));
    }
  }

  Future<void> _load(RideStage stage, int version) async {
    CrewStage? route;
    try {
      final response = await _client
          .get(Uri.parse(stage.file))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200 && version == _stageVersion) {
        route = await compute(_parseStage, (
          response.body,
          stage.pauses,
          stage.end,
        ));
      }
    } catch (_) {
      // Distances between pilots and stoppage detection also work without a map.
    }
    if (version != _stageVersion || _closed) return;
    _loading = false;
    _tracker.stage = route;
    _retry = _now + 60000;
    tick();
  }

  void tick() {
    if (_closed || !_foreground) return;
    if (_timer != null &&
        (_group == null || _elapsed.elapsedMilliseconds >= 15000)) {
      unawaited(_refresh());
    }
    if (!available) {
      if (_group != null) invalidate();
      return;
    }
    _syncStage();
    _report = _tracker.report(_group!, _now);
    notifyListeners();
  }

  void connection(bool online) {
    if (_closed || connected == online) return;
    connected = online;
    if (!online) _tracker.clear();
    tick();
  }

  void receive(WebsocketReceivePosition p) {
    if (!available || !connected) return;
    final group = _group!;
    final member = group.byId(p.userId);
    if (member == null ||
        member.pilot != null ||
        member.ridingGroup != group.me.ridingGroup) {
      return;
    }
    _tracker.accept(p, _now);
    // Batch simultaneous riders without waiting for the next roster poll.
    if (_guiding) {
      _positionsDue ??= Timer(const Duration(milliseconds: 350), () {
        _positionsDue = null;
        if (_guiding && available && connected) tick();
      });
    }
  }

  void withdraw(int id) {
    if (_closed) return;
    _tracker.forget(id);
    tick();
  }

  bool stillCurrent(Meeting target) {
    if (!available) return false;
    final current = report?.meeting;
    final stage = currentStage();
    return stage != null &&
        _stage == (stage.stepId, stage.journeyId, stage.pauses.toString()) &&
        current != null &&
        current.name == target.name &&
        current.point.distance(target.point) < 1;
  }

  @override
  void dispose() {
    _stop();
    _closed = true;
    _revision++;
    _tracker.clear();
    _group = null;
    _report = null;
    _clearStage();
    api.close();
    _client.close();
    super.dispose();
  }
}
