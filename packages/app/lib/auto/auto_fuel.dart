import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/fuel/fuel_selection.dart';
import 'package:hollybike/journey/navigation/guide_detour.dart';
import 'package:hollybike/journey/navigation/guide_fuel.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auto_tracks.dart';

typedef _Json = Map<String, dynamic>;
typedef _Station = ({
  int id,
  String title,
  String detail,
  Location point,
  double at,
  double rank,
});

/// As on the phone, read only the garage belonging to this login. The UI
/// engine can change the selected bike while the service is running.
Future<_Json> _preferences(SessionKey key, Directory root) async {
  final file = File('${root.path}/personal-owner');
  if (await FileSystemEntity.type(file.path, followLinks: false) !=
      FileSystemEntityType.file) {
    return {};
  }
  final owner = int.tryParse(await file.readAsString());
  if (owner == null || owner <= 0) return {};
  await (await SharedPreferences.getInstance()).reload();
  return FuelPreferences('fuel.${key.host}.$owner').read();
}

String _grade(_Json prefs) => fuelTypes.contains(prefs['fuel'])
    ? prefs['fuel'] as String
    : fuelTypes.first;

Record _filters(_Json prefs) => (
  _grade(prefs),
  prefs['garage'],
  prefs['card'],
  prefs['avoid'],
  prefs['recent'],
);

Future<_Json> _post(
  DioClient client,
  SessionKey key,
  String endpoint,
  Map<String, Object> body,
  CancelToken cancel,
) async {
  if ((await client.authPersistence?.currentSession)?.key != key) {
    throw const _Changed();
  }
  final response = await client.dio.post<_Json>(
    '/fuel/$endpoint',
    data: body,
    cancelToken: cancel,
    options: Options(
      extra: {AuthInterceptor.sessionKey: key},
      followRedirects: false,
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  if (response.data == null) throw const FormatException();
  return response.data!;
}

class _Changed implements Exception {
  const _Changed();
}

const _horizon = 80000.0;

// Same one-hundredth-degree rounding and 10 km spacing as FuelPlan.area.
// Only the chosen detour submits its entry, projection and return anchors.
List<List<double>> _centers(Location point, GuideRoute? route, double from) {
  List<double> round(Location p) => [
    for (final x in p.coordinates) (x * 100).round() / 100,
  ];
  final result = [round(point)];
  if (route != null) {
    final end = math.min(route.length, from + _horizon);
    for (var at = from; at < end; at += 10000) {
      result.add(round(route.point(at)));
    }
    result.add(round(route.point(end)));
  }
  return result;
}

typedef _Search = ({
  List rows,
  _Json prefs,
  int now,
  Location here,
  GuideRoute? route,
  double from,
  bool offline,
});

/// Search upcoming passes through a loop rather than clamping a pump already
/// behind the rider to their current position. Never replace a scheduled stop.
({double at, double gap})? _project(
  GuideRoute route,
  Location pump,
  double from,
) {
  final end = math.min(route.length, from + _horizon);
  if (end - from < 100) return null;
  final east = pump.eastScale;
  double? at;
  var gap = 3001.0, behind = 3001.0;
  final last = route.segment(end);
  for (var i = 0; i <= last; i++) {
    final a = route.path[i], b = route.path[i + 1];
    if (pump.y < math.min(a.y, b.y) - .028 ||
        pump.y > math.max(a.y, b.y) + .028 ||
        (pump.x - math.max(a.x, b.x)) * east > 3001 ||
        (math.min(a.x, b.x) - pump.x) * east > 3001) {
      continue;
    }
    final x = (b.x - a.x) * east, y = (b.y - a.y) * 111195;
    final px = (pump.x - a.x) * east, py = (pump.y - a.y) * 111195;
    final norm = x * x + y * y;
    if (norm <= 0) continue;
    final t = ((px * x + py * y) / norm).clamp(0.0, 1.0);
    final d =
        route.distances[i] + t * (route.distances[i + 1] - route.distances[i]);
    if (d > end) continue;
    final dx = px - x * t, dy = py - y * t;
    final distance = math.sqrt(dx * dx + dy * dy);
    if (d < from) {
      behind = math.min(behind, distance);
    } else if (distance < gap) {
      gap = distance;
      at = d;
    }
  }
  if (at == null || gap > 3000 || behind + 30 < gap) return null;
  return (at: at, gap: gap);
}

// Dense GPX geometry and station data are processed outside the UI isolate.
List<_Station> _select(_Search search) {
  final route = search.route, prefs = search.prefs;
  final grade = _grade(prefs);
  final avoid = prefs['avoid'] == true || route?.avoidHighways == true;
  final items = <_Station>[];
  final seen = <int>{};
  for (final row in search.rows.whereType<Map>()) {
    final id = row['id'], prices = row['fuels'], coords = row['point'];
    if (id is! int ||
        id <= 0 ||
        prices is! Map ||
        coords is! List ||
        prefs['card'] == true && row['card'] != true ||
        avoid && row['highway'] == true) {
      continue;
    }
    final rate = prices[grade];
    if (rate is! Map) continue;
    final price = rate['price'], time = rate['updated'];
    if (price is! num || !price.isFinite || price <= 0 || time is! int) {
      continue;
    }
    final old = search.now - time > 7 * Duration.millisecondsPerDay;
    if (old && prefs['recent'] == true) continue;
    final Location point;
    try {
      point = Location.read(coords);
    } on FormatException {
      continue;
    }
    if (!seen.add(id)) continue;
    double at = 0, gap = search.here.distance(point);
    if (route != null) {
      final match = _project(route, point, search.from);
      if (match == null) continue;
      at = match.at;
      gap = match.gap;
    } else if (gap > 10000) {
      continue;
    }
    final label = [row['brand'] ?? row['adresse'], row['ville']]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' · ');
    final title = label.isEmpty ? 'Station $grade' : label;
    final distance = route == null
        ? '${guideDistance(gap)} à vol d’oiseau'
        : 'Vers +${guideDistance(at - search.from)}';
    final euro = price.toStringAsFixed(3).replaceFirst('.', ',');
    items.add((
      id: id,
      title: title.length > 80 ? title.substring(0, 80) : title,
      detail:
          '$distance · $euro €/L${old ? " (ancien)" : ""}${search.offline ? " · hors ligne" : ""}',
      point: point,
      at: at,
      rank: route == null ? gap : at - search.from + gap * 2,
    ));
  }
  items.sort((a, b) => a.rank.compareTo(b.rank));
  return items.take(5).toList();
}

Map<String, Object> _row(_Station item, String key) => {
  'key': key,
  'title': item.title,
  'detail': item.detail,
  'point': item.point.coordinates,
};

/// Free riding starts a normal destination plan after confirmation. No
/// dedicated route changes, fuel readings or GPS sharing happen here.
Future<Map<String, Object>> nearbyAutoFuel(
  DioClient client,
  SessionKey owner,
  Directory root,
  Location here,
) async {
  final prefs = await _preferences(owner, root);
  final catalog = await _post(client, owner, 'stations', {
    'centers': _centers(here, null, 0),
  }, CancelToken());
  final items = await compute(_select, (
    rows: catalog['stations'] as List,
    prefs: prefs,
    now: DateTime.now().millisecondsSinceEpoch,
    here: here,
    route: null,
    from: 0.0,
    offline: false,
  ));
  return {
    'status': 'ready',
    'type': _grade(prefs),
    'stations': [for (final (i, item) in items.indexed) _row(item, '$i')],
  };
}

/// A shortlist belongs to one guide, one account and one explicit request.
/// Recheck GPS and the session after every deferred operation before applying
/// the same GuideDetour used by the handset. Nothing is written to the journal.
class AutoFuel {
  AutoFuel({
    required this.session,
    required this.data,
    required this.changed,
    DioClient? client,
    this.directory = recordingRoot,
    int Function()? clock,
  }) : _external = client,
       _now = clock ?? (() => DateTime.now().millisecondsSinceEpoch);

  final GuideSession session;
  final Map data;
  final void Function(bool routeChanged) changed;
  final Future<Directory> Function(SessionKey) directory;
  final int Function() _now;
  final DioClient? _external;
  DioClient? _internal;
  DioClient get _client => _external ?? (_internal ??= _newClient());
  static DioClient _newClient() {
    final client = DioClient(
      authPersistence: AuthPersistence.isolated(background: true),
    );
    client.dio.options
      ..connectTimeout = const Duration(seconds: 8)
      ..sendTimeout = const Duration(seconds: 10);
    return client;
  }

  bool _closed = false;
  int _revision = 0, _offered = 0;
  Record? _selectionFilters;
  CancelToken _cancel = CancelToken();
  String _status = 'idle', _type = '';
  String? _message;
  Map<String, _Station> _items = {};
  bool get _online => data['network'] == true;
  bool get _available =>
      data['simulation'] != true &&
      data['account'] is String &&
      (_online || data['event'] is int && data['event'] > 0);
  bool get _located =>
      session.fresh(_now()) &&
      !session.uncertainGps &&
      !session.checkingDirection &&
      !session.arrived;
  bool get _canAdd =>
      _online &&
      _located &&
      !session.approachingStart &&
      session.canAddStop(_now());
  bool get _canCancel =>
      session.detour != null &&
      _located &&
      !session.moving &&
      session.fix!.speed >= 0;
  bool get _current =>
      _status == 'ready' &&
      _located &&
      !session.off &&
      session.current == session.original &&
      _now() >= _offered &&
      _now() - _offered < 90000;

  Map<String, Object?> get state => {
    'available': _available,
    'active': session.detour != null,
    'canAdd': _canAdd,
    'canCancel': _canCancel,
    'status': _status,
    'type': _type,
    'message': ?_message,
    'stations': [
      if (_current)
        for (final entry in _items.entries)
          if (entry.value.at >= session.at) _row(entry.value, entry.key),
    ],
  };

  Future<SessionKey> _account() async {
    final key = (await _client.authPersistence?.currentSession)?.key;
    if (key == null || accountFolder(key) != data['account']) {
      throw const _Changed();
    }
    return key;
  }

  Future<GuideFuel?> loadRange() async {
    if (_closed || data['account'] is! String || data['simulation'] == true) {
      return null;
    }
    try {
      final owner = await _account();
      final prefs = await _preferences(owner, await directory(owner));
      if (_closed || prefs['reading'] == null || await _account() != owner) {
        return null;
      }
      return GuideFuel.read(
        prefs,
        GuideFuel.scope(session.original, data['step'] as int?),
        _now(),
      );
    } catch (_) {
      return null;
    }
  }

  void reset() {
    _revision++;
    _cancel.cancel();
    _cancel = CancelToken();
    _items = {};
    _selectionFilters = null;
    _type = '';
    _status = 'idle';
    _message = null;
  }

  void dispose() {
    _closed = true;
    reset();
    _internal?.dio.close(force: true);
  }

  void _report(String status, [String? message, bool routeChanged = false]) {
    _status = status;
    _message = message;
    if (status != 'ready') _items = {};
    changed(routeChanged);
  }

  Future<void> action(String command) async {
    if (_closed) return;
    if (command == 'autoFuelClear') {
      reset();
      changed(false);
      return;
    }
    if (_status == 'loading' || _status == 'adding') return;
    if (command == 'autoFuelCancel') {
      if (_canCancel && session.removeStop()) {
        reset();
        _report('cancelled', 'Retour au tracé initial', true);
      } else {
        _report('error', 'Annulation à l’arrêt avec un signal GPS précis.');
      }
      return;
    }
    if (!_available ||
        !_located ||
        session.detour != null ||
        session.off ||
        session.connector != null ||
        session.approachingStart) {
      _report('error', 'Rejoignez le tracé avec un GPS précis.');
      return;
    }
    final select = command.startsWith('autoFuel:');
    final station = select
        ? _items[command.substring('autoFuel:'.length)]
        : null;
    final filters = _selectionFilters;
    if (select && (station == null || !_canAdd || !_current)) {
      _report('error', 'À l’arrêt, actualisez la liste des stations.');
      return;
    }
    if (!select && command != 'autoFuel') return;
    reset();
    final token = _revision;
    _report(select ? 'adding' : 'loading');
    try {
      final owner = await _account();
      if (token != _revision) return;
      final root = await directory(owner);
      final prefs = await _preferences(owner, root);
      if (token != _revision) return;
      _type = _grade(prefs);
      if (select) {
        if (filters != _filters(prefs)) {
          _report('error', 'Préférences modifiées. Relancez la recherche.');
          return;
        }
        await _install(token, owner, station!, prefs);
      } else {
        await _search(token, owner, root, prefs);
      }
    } on _Changed {
      if (token == _revision) {
        _report('error', 'Compte modifié. Relancez le guidage.');
      }
    } catch (_) {
      if (token == _revision) {
        _report(
          'error',
          select
              ? 'Détour indisponible. Tracé inchangé.'
              : 'Stations indisponibles.',
        );
      }
    }
  }

  Future<void> _search(
    int token,
    SessionKey owner,
    Directory root,
    _Json prefs,
  ) async {
    if (!_located) {
      _report('error', 'Signal GPS indisponible.');
      return;
    }
    final here = session.fix!.point,
        from = session.at,
        route = session.original;
    final List rows;
    if (_online) {
      final catalog = await _post(_client, owner, 'stations', {
        'centers': _centers(here, route, from),
      }, _cancel);
      rows = catalog['stations'] as List;
    } else {
      final tracks = await autoTracks(root, accountFolder(owner));
      final pack = tracks
          .where(
            (t) =>
                t.pack.id == data['event'] &&
                (data['step'] == null || t.step['id'] == data['step']),
          )
          .firstOrNull
          ?.pack;
      rows = pack?.data['stations'] as List? ?? const [];
    }
    if (token != _revision) return;
    final items = await compute(_select, (
      rows: rows,
      prefs: prefs,
      now: _now(),
      here: here,
      route: route,
      from: from,
      offline: !_online,
    ));
    await _account();
    if (token != _revision) return;
    if (!_located || session.current != route || session.off) {
      _report('error', 'Position modifiée. Relancez la recherche.');
      return;
    }
    final id = math.Random.secure().nextInt(1 << 32);
    _offered = _now();
    _selectionFilters = _filters(prefs);
    _items = {
      for (final (i, item) in items.indexed)
        if (item.at >= session.at) '$id-$i': item,
    };
    _report(
      'ready',
      _items.isEmpty ? 'Aucune station $_type sur la suite du trajet.' : null,
    );
  }

  Future<void> _install(
    int token,
    SessionKey owner,
    _Station item,
    _Json prefs,
  ) async {
    if (!_canAdd || item.at < session.at) {
      _report('error', 'Position modifiée. Tracé inchangé.');
      return;
    }
    final route = session.original;
    var start = math.max(session.at, item.at - 1500);
    var end = math.min(route.length, item.at + 1500);
    for (final stop in route.checkpoints) {
      if (stop.at <= item.at) {
        start = math.max(start, stop.at);
      } else {
        end = math.min(end, stop.at);
      }
    }
    if (route.point(start).distance(route.point(end)) < 25) {
      throw const FormatException();
    }
    final leg = await _post(_client, owner, 'route', {
      'stationId': item.id,
      'avoidHighway': prefs['avoid'] == true || route.avoidHighways,
      'start': route.point(start).coordinates,
      'via': route.point(item.at).coordinates,
      'end': route.point(end).coordinates,
    }, _cancel);
    if (token != _revision) return;
    final choice = FuelSelection(
      name: item.title,
      point: item.point.coordinates,
      entry: start,
      exit: end,
      route: leg,
    );
    final detour = await compute(GuideDetour.prepare, (route, choice));
    await _account();
    if (token != _revision) return;
    if (!_canAdd || !session.addStop(detour, _now())) {
      _report('error', 'Position modifiée. Tracé inchangé.');
      return;
    }
    _report('added', 'Pause ajoutée · Retour au ${choice.returnLabel}', true);
  }
}

Future<String> savedAutoFuel(SessionKey key, Directory root) async =>
    _grade(await _preferences(key, root));
