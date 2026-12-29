import 'dart:async';

import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_fuel.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/shared/http/dio_client.dart';

import 'auto_crew.dart';
import 'auto_coordination.dart';
import 'auto_fuel.dart';
import 'auto_rescue.dart';

/// Live inputs belong to the projecting service only while it owns guidance.
/// Neither Android Auto nor the activity starts a second GPS subscription.
class AutoLive {
  AutoLive(this.session, Map data, this._now, this._publish, this._send)
    : weather = data['weather'] == true && data['network'] == true,
      // Do not retain the potentially large checkpoint or the packed route.
      _data = {
        for (final key in const [
          'account',
          'event',
          'step',
          'network',
          'crewSelf',
          'crewEnabled',
          'regrouping',
          'variant',
          'simulation',
        ])
          key: data[key],
      };

  final GuideSession session;
  final int Function() _now;
  final void Function({bool force}) _publish;
  final void Function(String, Object) _send;
  final Map _data;
  late final _fuel = AutoFuel(
    session: session,
    data: _data,
    changed: _fuelChanged,
    clock: _now,
  );
  var _signal = AutoSignal();
  final _coordination = AutoCoordination();
  final _rescue = AutoRescue();
  bool weather;
  bool _active = false;
  int _revision = 0, _retryAuth = 0, _nextAttempt = 0;
  bool _authorizing = false;
  SessionKey? _owner;
  DioClient? _client;
  AutoCrew? _crew;
  GuideFuel? _range;
  GuideConditions? _report;
  GuideConditionsSource? _request;
  GuideRoute? _route;
  Record? _lastFuel;

  GuideScene scene(int now, {required bool gpsLost}) => GuideScene.read(
    session,
    now,
    gpsLost: gpsLost,
    crew: _crew,
    fuel: _range,
    conditions: _report,
    weatherEnabled: _active && weather,
    loading: _request != null,
  );

  void project(bool enabled) {
    if (!enabled) {
      if (!_active) return;
      _active = false;
      _revision++;
      _authorizing = false;
      _retryAuth = 0;
      _clear();
      return;
    }
    if (session.original.cycling ||
        _data['simulation'] == true ||
        _data['account'] is! String ||
        session.arrived) {
      return;
    }
    if (!_active) {
      _active = true;
      if (_data['network'] != true) unawaited(_readRange(_revision));
    }
    _publishFuel(force: true);
    refresh();
  }

  Future<void> _readRange(int revision) async {
    final reading = await _fuel.loadRange();
    if (!_active || revision != _revision || reading == null) return;
    _range = reading;
    _publish();
  }

  void accept(int now) {
    if (!_active) return;
    _signal.accept(session, now);
    refresh();
  }

  void refresh() {
    if (!_active) return;
    _publishFuel();
    if (session.arrived) return project(false);
    if (_data['network'] != true) return;
    if (!_authorizing && _now() >= _retryAuth) {
      unawaited(_authorize(_revision));
    }
    _conditions();
  }

  Future<void> _authorize(int revision) async {
    _authorizing = true;
    _retryAuth = _now() + 15000;
    try {
      final client = _client ??= DioClient(
        authPersistence: AuthPersistence.isolated(background: true),
      );
      client.dio.options
        ..followRedirects = false
        ..connectTimeout = const Duration(seconds: 8)
        ..sendTimeout = const Duration(seconds: 10);
      final key = (await client.authPersistence?.currentSession)?.key;
      if (revision != _revision || !_active) return;
      if (key == null || accountFolder(key) != _data['account']) {
        _clear();
        _publish();
        return;
      }
      if (_owner == key) return;
      _owner = key;
      unawaited(_readRange(_revision));
      _crew = AutoCrew.restore(client, key, _data, session.original)
        ?..addListener(_publish)
        ..guidance(true);
      _conditions();
      _publish();
    } catch (_) {
      if (revision == _revision && _active) {
        _clear();
        _publish();
      }
    } finally {
      if (revision == _revision) _authorizing = false;
    }
  }

  void _clear() {
    _coordination.close();
    _rescue.close();
    _request?.close();
    _request = null;
    _route = null;
    _report = null;
    _crew
      ?..removeListener(_publish)
      ..dispose();
    _crew = null;
    _client?.dio.close(force: true);
    _client = null;
    _owner = null;
    _signal = AutoSignal();
    _range = null;
    _fuel.reset();
    _lastFuel = null;
    if (_active) _publishFuel();
  }

  void _conditions({bool force = false}) {
    final owner = _owner;
    if (owner == null || !_active || session.arrived) return;
    final route = session.current, now = _now();
    if (!force && _route == route) {
      if (_request != null ||
          now < _nextAttempt ||
          _report?.refreshDue(session, now) == false) {
        return;
      }
    }
    _request?.close();
    _route = route;
    _nextAttempt = now + 60000;
    final source = _request = GuideConditionsService(
      RoadbookService(_client!, owner, 0, null),
    );
    unawaited(_load(source, route, now));
  }

  Future<void> _load(
    GuideConditionsSource source,
    GuideRoute route,
    int now,
  ) async {
    try {
      final result = await source.load(session, now, weather: weather);
      if (_request == source && route == session.current) {
        _report = result.retaining(_report, session, _now());
      }
    } catch (_) {
      // Keep any still-current reports until their normal expiration.
    } finally {
      if (_request == source) {
        source.close();
        _request = null;
        _publish();
      }
    }
  }

  Future<void> action(String command) async {
    if (!_active || session.arrived) return;
    if (command.startsWith('autoLocal')) {
      final revision = _revision;
      return _rescue.run(
        command,
        identity: _data,
        guide: session,
        now: _now,
        stopped: () =>
            _active &&
            revision == _revision &&
            _signal.stopped(session, _now()),
        send: (value) => _send('rescue', value),
        launched: () {
          _fuel.reset();
          _report = null;
          _publish(force: true);
          _publishFuel(force: true);
        },
      );
    }
    if (command.startsWith('autoFuel')) return _fuel.action(command);
    if (_data['network'] != true) return;
    if (command.startsWith('autoDay')) {
      final revision = _revision;
      await _coordination.run(
        command,
        crew: _crew,
        identity: _data,
        guide: session,
        stopped: () =>
            _active &&
            revision == _revision &&
            _signal.stopped(session, _now()),
        send: (data) => _send('coordination', data),
        launch: (route, version) {
          if (!session.followPlan(route, version, _now())) return false;
          _data['variant'] = true;
          _fuel.reset();
          _report = null;
          _conditions(force: true);
          _publish(force: true);
          _publishFuel(force: true);
          return true;
        },
      );
    } else if (command == 'autoWeather') {
      weather = !weather;
      _conditions(force: true);
      _publish(force: true);
    } else if (command.startsWith('autoSignal:')) {
      final revision = _revision;
      final feedback = await _signal.send(_crew, command, session, _now());
      if (_active && revision == _revision) _send('groupFeedback', feedback);
    }
  }

  void _fuelChanged(bool routeChanged) {
    if (!_active) return;
    _publishFuel(force: true);
    if (routeChanged) {
      _conditions(force: true);
      _publish(force: true);
    }
  }

  void _publishFuel({bool force = false}) {
    final state = _fuel.state;
    final key = (
      state['active'],
      state['canAdd'],
      state['canCancel'],
      (state['stations'] as List).length,
    );
    if (!force && key == _lastFuel) return;
    _lastFuel = key;
    _send('fuel', state);
  }

  void dispose() {
    project(false);
    _fuel.dispose();
  }
}
