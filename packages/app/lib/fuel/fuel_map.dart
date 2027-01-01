import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/journey/map_palette.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'fuel_repository.dart';
import 'fuel_selection.dart';

class FuelButton extends StatelessWidget {
  const FuelButton({
    super.key,
    this.track,
    this.fileUrl,
    this.stepId,
    this.title,
  });
  final Future<String?> Function()? track;
  final String? fileUrl;
  final String? title;
  final int? stepId;

  static Future<Map<String, dynamic>?> choose(
    BuildContext context,
    List points,
  ) => Navigator.of(context).push(
    MaterialPageRoute<Map<String, dynamic>>(
      builder: (_) => _FuelMap(
        title: 'Arrêt carburant',
        picker: true,
        track: Future.value(jsonEncode({'points': points})),
        along: true,
      ),
    ),
  );

  static Future<FuelSelection?> open(
    BuildContext context, {
    Future<String?>? track,
    String? fileUrl,
    String? title,
    Stream<Position>? privateGps,
    bool along = false,
    double? progress,
    bool guidance = false,
    bool startGuidance = false,
    int? stepId,
  }) => Navigator.of(context).push<FuelSelection>(
    MaterialPageRoute<FuelSelection>(
      builder: (_) => _FuelMap(
        stepId: stepId,
        title: title,
        track: track,
        fileUrl: fileUrl,
        privateGps: privateGps,
        along: along,
        progress: progress,
        guidance: guidance,
        startGuidance: startGuidance,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton.filled(
      tooltip: 'Pause essence',
      icon: const Icon(Icons.local_gas_station_rounded),
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        foregroundColor: colors.secondary,
        backgroundColor: colors.primaryContainer.withValues(alpha: .96),
        side: BorderSide(color: colors.secondary.withValues(alpha: .3)),
      ),
      onPressed: () => open(
        context,
        stepId: stepId,
        title: title,
        track: track?.call(),
        fileUrl: fileUrl,
      ),
    );
  }
}

class _FuelMap extends StatefulWidget {
  const _FuelMap({
    this.title,
    this.track,
    this.fileUrl,
    this.stepId,
    this.privateGps,
    this.progress,
    this.picker = false,
    this.guidance = false,
    this.startGuidance = false,
    required this.along,
  });
  final bool along;
  final double? progress;
  final bool picker, guidance, startGuidance;
  final Stream<Position>? privateGps;
  final String? title;
  final int? stepId;
  final Future<String?>? track;
  final String? fileUrl;

  @override
  State<_FuelMap> createState() => _FuelMapState();
}

class _FuelMapState extends State<_FuelMap> with WidgetsBindingObserver {
  static const _origin = 'https://appassets.androidplatform.net';
  static const _url =
      '$_origin/assets/flutter_assets/assets/ride_map/fuel.html';
  static const _sources = {
    'https://www.data.gouv.fr/datasets/prix-des-carburants-en-france-flux-instantane-v2-amelioree',
    'https://www.data.gouv.fr/datasets/referentiel-des-noms-et-enseignes-de-stations-service-enrichi-par-openstreetmap',
    'https://opendatacommons.org/licenses/odbl/1-0/',
  };
  late final FuelRepository _repository;
  late final FuelPreferences? _preferences;
  InAppWebViewController? _web;
  StreamSubscription<dynamic>? _gps;
  final _stations = <int, List<dynamic>>{};
  // Mirror the WebView's bounded cache, scoped to this guidance picker.
  // Never accept a shape supplied by the page as a navigation instruction.
  int _nextToken = 0;
  final _detours = <int, ({int id, Map<String, dynamic> route})>{};
  bool get _fixedOrigin => widget.guidance && widget.progress != null;
  bool get _canChooseStop => _fixedOrigin || widget.startGuidance;
  String? _locationIssue;
  bool _blocked = false;
  bool _ready = false;
  bool _failed = false;
  int _locationVersion = 0;
  bool _foreground = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _repository = FuelRepository(context.read<DioClient>());
    _preferences = FuelPreferences.current(context);
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer(const Duration(seconds: 26), _fail);
  }

  void _fail() {
    if (mounted && !_failed) setState(() => _failed = true);
    _stopLocation();
    _repository.close();
  }

  void _stopLocation() {
    _locationVersion++;
    _gps?.cancel();
    _gps = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _stopLocation();
    _repository.close();
    _web = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_ready || _failed) return;
    if (_foreground && !widget.picker) {
      _locate();
    } else {
      _stopLocation();
    }
  }

  Future<void> _fix(List<double>? point, [String? issue]) async {
    if (!mounted || !_foreground || _failed) return;
    _locationIssue = issue;
    await _web?.evaluateJavascript(
      source: 'fuelPosition(${jsonEncode(point)},${jsonEncode(issue)})',
    );
  }

  Future<void> _locate({bool ask = false}) async {
    // Guidance already owns a live fix and closes this tool on movement.
    // Avoid a second GPS listener or a wrong pass on a closed loop.
    if (_fixedOrigin || !_foreground || _failed || widget.picker) return;
    _stopLocation();
    final version = _locationVersion;
    bool valid() => mounted && _foreground && version == _locationVersion;
    try {
      await _fix(null, 'searching');
      if (!mounted || !valid()) return;
      if (widget.privateGps case final stream?) {
        _gps = stream.listen(
          (p) {
            if (valid()) _fix([p.longitude, p.latitude]);
          },
          onDone: () {
            if (valid()) _fix(null);
          },
        );
        return;
      }
      final bloc = context.read<MyPositionBloc>();
      final facade = bloc.locationFacade;
      if (bloc.state.isRunning) {
        void forward() {
          final fix = facade.lastFix;
          if (valid() &&
              fix != null &&
              DateTime.now().difference(fix.time).inSeconds < 60) {
            _fix([fix.lng, fix.lat]);
          }
        }

        forward();
        _gps = facade.getPositionStream().listen((_) => forward());
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (valid()) await _fix(null, 'disabled');
        return;
      }
      if (!valid()) return;
      var permission = await Geolocator.checkPermission();
      if (!valid()) return;
      if (ask && permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        // Android only reports a permanent denial on the request itself.
        // The permission dialog can pause/resume this screen in the meantime.
        _blocked = permission == LocationPermission.deniedForever;
        if (!valid() && mounted && _foreground && !_failed && _blocked) {
          await _locate();
          return;
        }
      }
      if (!valid()) return;
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        await _fix(
          null,
          _blocked || permission == LocationPermission.deniedForever
              ? 'blocked'
              : 'denied',
        );
        return;
      }
      _blocked = false;
      if (!valid()) return;
      _gps =
          Geolocator.getPositionStream(
            locationSettings: AndroidSettings(
              forceLocationManager: true,
              accuracy: LocationAccuracy.high,
              distanceFilter: 25,
              intervalDuration: const Duration(seconds: 5),
            ),
          ).listen(
            (p) {
              if (valid() &&
                  p.accuracy < 150 &&
                  DateTime.now().difference(p.timestamp).inSeconds < 60) {
                _fix([p.longitude, p.latitude]);
              }
            },
            onError: (_) {
              if (valid()) _fix(null);
            },
          );
    } catch (_) {
      if (valid()) await _fix(null);
    }
  }

  Future<String> _track() async {
    try {
      final prepared = await widget.track;
      if (prepared != null) return prepared;
      if (widget.fileUrl != null) {
        final response = await http
            .get(Uri.parse(widget.fileUrl!))
            .timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) {
          return await compute(prepareReplay, response.body);
        }
      }
    } catch (_) {
      // Nearby search can operate without a planned track.
    }
    return '{"points":[]}';
  }

  Future<void> _open(InAppWebViewController controller, WebUri? url) async {
    if (url.toString() != _url || _ready || _failed) return;
    final track = await _track();
    final prefs = await _preferences?.read() ?? {};
    if (!mounted || _failed) return;
    final options = jsonEncode({
      'title': widget.title,
      'day': Theme.of(context).brightness == Brightness.light,
      'palette': ?mapPalette(Theme.of(context).colorScheme)?.web,
      'reduced': MediaQuery.disableAnimationsOf(context),
      'preferences': prefs,
      'along': widget.along,
      'progress': ?widget.progress,
      'picker': widget.picker,
      'guidance': widget.guidance,
      'startGuidance': widget.startGuidance,
      'stepId': widget.stepId,
    });
    final ok = await controller.evaluateJavascript(
      source: 'openFuel($track,$options)',
    );
    if (ok != true) return _fail();
    _timer?.cancel();
    _ready = true;
    if (_foreground && !widget.picker) unawaited(_locate(ask: true));
  }

  Future<dynamic> _handle(JavaScriptHandlerFunctionData data) async {
    if (!mounted ||
        _failed ||
        !data.isMainFrame ||
        data.requestUrl.toString() != _url ||
        data.args.isEmpty) {
      return null;
    }
    final value = data.args.length > 1 ? data.args[1] : null;
    switch (data.args.first) {
      case 'back':
        Navigator.of(context).maybePop();
        return null;
      case 'locate':
        if (!_foreground || widget.picker || _fixedOrigin) return null;
        if (_locationIssue == 'blocked' || _locationIssue == 'disabled') {
          try {
            final opened = _locationIssue == 'blocked'
                ? await Geolocator.openAppSettings()
                : await Geolocator.openLocationSettings();
            if (opened) return null;
          } catch (_) {
            // Some Android hosts don't expose a settings activity.
          }
          if (mounted && _foreground) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Ouvrez les paramètres de localisation du téléphone.',
                ),
              ),
            );
          }
        } else {
          await _locate(ask: true);
        }
        return null;
      case 'preferences':
        if (value is Map && fuelTypes.contains(value['fuel'])) {
          return await _preferences?.save(Map<String, dynamic>.from(value)) ??
              false;
        }
        return false;
      case 'groupRange':
        final stepId = widget.stepId;
        if (stepId == null || !_foreground || value is! Map) return null;
        final action = value['action'];
        if (action == 'read' || action == 'clear') {
          return _repository.groupRange(stepId, action: action);
        }
        if (action != 'share' ||
            value['reach'] is! int ||
            value['full'] is! int ||
            !fuelTypes.contains(value['fuel'])) {
          return null;
        }
        return _repository.groupRange(
          stepId,
          action: 'share',
          reach: value['reach'],
          full: value['full'],
          fuel: value['fuel'],
        );
      case 'cached':
      case 'stations':
        final catalog = data.args.first == 'cached'
            ? await _repository.cached()
            : await _repository.catalog(value as List);
        if (catalog != null) {
          _stations.clear();
          for (final s in catalog['stations']) {
            _stations[s['id'] as int] = s['point'] as List;
          }
        }
        return catalog;
      case 'route':
        if (!_foreground ||
            value is! Map ||
            !_stations.containsKey(value['stationId'])) {
          return null;
        }
        final result = await _repository.route(
          Map<String, dynamic>.from(value),
        );
        final id = value['stationId'];
        if (_canChooseStop &&
            mounted &&
            id is int &&
            value['end'] != null &&
            result != null) {
          if (_detours.length >= 100) _detours.remove(_detours.keys.first);
          // The same station can have different estimates with and without
          // highways. Only apply the exact estimate shown on the sheet.
          final token = ++_nextToken;
          _detours[token] = (id: id, route: result);
          return {...result, 'token': token};
        }
        return result;
      case 'stop':
        if (!_canChooseStop ||
            !_foreground ||
            value is! Map ||
            value['name'] is! String ||
            value['name'].length > 80 ||
            value['entry'] is! num ||
            value['exit'] is! num ||
            ModalRoute.isCurrentOf(context) != true) {
          return false;
        }
        final point = _stations[value['id']];
        final item = _detours[value['token']];
        if (point == null || item == null || item.id != value['id']) {
          return false;
        }
        Navigator.of(context).pop(
          FuelSelection(
            name: value['name'],
            point: point,
            entry: (value['entry'] as num).toDouble(),
            exit: (value['exit'] as num).toDouble(),
            route: item.route,
          ),
        );
        return true;
      case 'pick':
        if (!widget.picker ||
            !_foreground ||
            value is! Map ||
            value['name'] is! String ||
            value['name'].length > 80) {
          return false;
        }
        final point = _stations[value['id']];
        if (point == null || ModalRoute.isCurrentOf(context) != true) {
          return false;
        }
        Navigator.of(context)
            .pop(<String, dynamic>{'point': point, 'name': value['name']});
        return true;
      case 'navigate':
        if (value is! Map || !_foreground) return false;
        final point = _stations[value['id']];
        if (point == null) return false;
        final target = '${point[1]},${point[0]}';
        final url = value['app'] == 'waze'
            ? Uri.https('www.waze.com', '/ul', {
                'll': target,
                'navigate': 'yes',
              })
            : Uri.https('www.google.com', '/maps/dir/', {
                'api': '1',
                'destination': target,
                'travelmode': 'driving',
              });
        try {
          return await launchUrl(url, mode: LaunchMode.externalApplication);
        } catch (_) {
          return false;
        }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: _failed
            ? Center(
                child: TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Carte indisponible · Retour'),
                ),
              )
            : InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(_url)),
                initialSettings: InAppWebViewSettings(
                  webViewAssetLoader: WebViewAssetLoader(
                    pathHandlers: [AssetsPathHandler(path: '/assets/')],
                  ),
                  javaScriptBridgeOriginAllowList: {_origin},
                  javaScriptBridgeForMainFrameOnly: true,
                  javaScriptHandlersForMainFrameOnly: true,
                  javaScriptHandlersOriginAllowList: {
                    r'^https://appassets\.androidplatform\.net/?$',
                  },
                  allowFileAccess: false,
                  allowContentAccess: false,
                  useShouldOverrideUrlLoading: true,
                  supportZoom: false,
                  disableContextMenu: true,
                ),
                shouldOverrideUrlLoading: (_, action) async {
                  final url = action.request.url.toString();
                  if (url == _url) return NavigationActionPolicy.ALLOW;
                  if (_sources.contains(url) && action.hasGesture == true) {
                    await launchUrl(
                      Uri.parse(url),
                      mode: LaunchMode.externalApplication,
                    );
                  }
                  return NavigationActionPolicy.CANCEL;
                },
                onWebViewCreated: (controller) {
                  _web = controller;
                  controller.addJavaScriptHandler(
                    handlerName: 'fuel',
                    callback: _handle,
                  );
                },
                onLoadStop: _open,
                onReceivedError: (_, request, error) {
                  if (request.isForMainFrame == true) _fail();
                },
              ),
      ),
    );
  }
}
