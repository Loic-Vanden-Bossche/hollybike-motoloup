import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:geolocator/geolocator.dart'
    show Geolocator, LocationAccuracy, LocationSettings, LocationPermission;
import 'package:hollybike/journey/map_palette.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../services/radar_service.dart';
import '../services/route_weather.dart';
import '../types/weather_focus.dart';
import '../types/weather_trip.dart';
import 'radar_controls.dart';
import 'radar_playback.dart';

Future<void> openRadar(
  BuildContext context, {
  required String title,
  List<List<List<num>>> lines = const [],
  List<num>? focus,
  List<num>? marker,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        RadarScreen(title: title, lines: lines, focus: focus, marker: marker),
  ),
);

Future<void> openPassageRadar(BuildContext context, WeatherFocus focus) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RadarScreen(
          title: focus.title,
          lines: focus.lines,
          focus: focus.point,
          focusLabel: focus.name,
        ),
      ),
    );

/// The forecast map already has the route. Reuse it, even during a departure
/// simulation, but never treat the simulated time as the radar clock.
Future<void> openEventRadar(
  BuildContext context,
  WeatherTrip trip, {
  int? place,
  Map<String, dynamic>? plan,
  int? stopIndex,
}) {
  final location = trip.places.elementAtOrNull(place ?? 0)?.position;
  final stops = plan?['stops'] as List?;
  final stop = stopIndex == null ? null : stops?.elementAtOrNull(stopIndex);
  final usePoint = place != null || !trip.hasStage;
  final point = location == null
      ? null
      : [location.longitude, location.latitude];
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RadarScreen(
        title: trip.details.event.name,
        lines: plan?['lines'] as List? ?? const [],
        trip: plan == null && trip.hasStage ? trip : null,
        focus: stop != null
            ? List<num>.from(stop['point'])
            : usePoint
            ? point
            : null,
        fallback: point,
        focusLabel: stop != null
            ? stop['name']
            : usePoint && location != null
            ? weatherPlaceName(location)
            : null,
      ),
    ),
  );
}

class RadarAction extends StatelessWidget {
  const RadarAction({super.key, required this.trip, this.place});
  final WeatherTrip trip;
  final int? place;
  @override
  Widget build(BuildContext context) => RideAction(
    icon: Icons.radar_rounded,
    label: 'Radar des précipitations',
    detail: MediaQuery.textScalerOf(context).scale(14) > 20
        ? null
        : Text(
            trip.hasTrack
                ? 'Observations sur le tracé · 2 h'
                : 'Pluie et neige observées · 2 h',
          ),
    onTap: () => openEventRadar(context, trip, place: place),
  );
}

/// Only coordinates are passed to the local renderer. GPX URLs, member data,
/// event identifiers and the rest of the forecast never enter its WebView.
class RadarScreen extends StatefulWidget {
  const RadarScreen({
    super.key,
    required this.title,
    this.lines = const [],
    this.focus,
    this.focusLabel,
    this.marker,
    this.trip,
    this.fallback,
  });
  final String title;
  final List lines;
  final List<num>? focus, marker, fallback;
  final String? focusLabel;
  final WeatherTrip? trip;
  @override
  State<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends State<RadarScreen> with WidgetsBindingObserver {
  static const _url =
      'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map/radar.html';
  final _service = RadarService();
  final _client = http.Client();
  late final _player = RadarPlayback(_frame);
  InAppWebViewController? _web;
  Timer? _timeout, _update;
  int _version = 0;
  bool _ready = false,
      _active = true,
      _locating = false,
      _fetching = false,
      _noTrack = false;
  String? _error;
  final _stages = <int>{};
  bool _loadingTrack = false;
  List<num>? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _position = widget.marker;
    _start();
  }

  Future<void> _route() async {
    final trip = widget.trip;
    if (trip == null || _loadingTrack || !_ready || _error != null) return;
    final version = _version;
    final routes = RouteWeather.stages(trip.details);
    final source = RouteWeather(_client);
    final missing = [
      for (var i = 0; i < routes.length; i++)
        if (!_stages.contains(i)) i,
    ].iterator;
    setState(() {
      _loadingTrack = true;
      _noTrack = false;
    });
    bool current() => mounted && version == _version && _error == null;
    Future<void> worker() async {
      while (current() && missing.moveNext()) {
        final index = missing.current;
        try {
          final line = await source.radarLine(routes[index]);
          if (!current()) return;
          final ok = await _web?.evaluateJavascript(
            source: 'radarStage($index,${routes.length},${jsonEncode(line)})',
          );
          if (current() && ok == true) _stages.add(index);
        } catch (_) {
          // Keep the radar and previous stages visible. Retry only missing lines.
        }
      }
    }

    await Future.wait([worker(), worker()]);
    if (current()) {
      setState(() {
        _loadingTrack = false;
        _noTrack = _stages.length != routes.length;
      });
    }
  }

  void _start() {
    _version++;
    _error = null;
    _ready = _noTrack = _fetching = false;
    _web = null;
    if (!RideMap.supported) {
      _error = 'Le radar nécessite la carte interactive Android.';
      return;
    }
    _stages.clear();
    _loadingTrack = false;
    final version = _version;
    _timeout = Timer(const Duration(seconds: 30), () => _fail(version));
  }

  void _fail(int version, {bool network = false}) {
    if (!mounted || version != _version) return;
    _timeout?.cancel();
    _update?.cancel();
    _web = null;
    _player.suspend();
    setState(() {
      _version++;
      _error = network
          ? 'Les images radar sont indisponibles ou trop anciennes.'
          : 'La carte radar n’a pas pu être ouverte.';
    });
  }

  Future<void> _open(InAppWebViewController web, int version) async {
    if (!mounted || version != _version || _web != null) return;
    _web = web;
    try {
      final data = {
        'lines': [
          for (final line in widget.lines)
            if (line is List && line.length >= 2)
              [
                for (final p in line) [p[0], p[1]],
              ],
        ],
        'focus': widget.focus,
        'fallback': widget.fallback,
        'focusLabel': widget.focusLabel,
        'marker': _position,
        'day': Theme.of(context).brightness == Brightness.light,
        'palette': ?mapPalette(Theme.of(context).colorScheme)?.web,
        'reduced': MediaQuery.disableAnimationsOf(context),
      };
      final ok = await web.evaluateJavascript(
        source: 'openRadar(${jsonEncode(data)})',
      );
      if (ok != true) _fail(version);
    } catch (_) {
      _fail(version);
    }
  }

  void _message(int version, String message) {
    if (!mounted || version != _version) return;
    if (message == 'radar:ready' && !_ready) {
      _timeout?.cancel();
      setState(() => _ready = true);
      _resume();
      unawaited(_route());
    } else if (message == 'radar:error') {
      _fail(version);
    } else if (_active &&
        (message.startsWith('radar:loaded:') ||
            message.startsWith('radar:failed:'))) {
      final time = int.tryParse(message.split(':').last);
      if (time != null) {
        _player.complete(time, ok: message.startsWith('radar:loaded:'));
      }
    }
  }

  Future<void> _refresh({bool force = false}) async {
    if (!_active || !_ready || _fetching || _error != null) return;
    final version = _version;
    _fetching = true;
    try {
      final next = await _service.load(refresh: force);
      if (mounted && version == _version && _active) {
        _player.update(next, restart: force || _player.failed);
      }
    } catch (_) {
      if (_active) _fail(version, network: true);
    } finally {
      if (version == _version) _fetching = false;
    }
  }

  Future<void> _call(String source) async {
    final version = _version;
    try {
      await _web?.evaluateJavascript(source: source);
    } catch (_) {
      if (_active) _fail(version);
    }
  }

  void _frame(int time, double opacity, String path) {
    if (_active) _call('radarFrame($time,$opacity,${jsonEncode(path)})');
  }

  void _resume() {
    if (!_ready || !_active || _error != null) return;
    _refresh();
    _update?.cancel();
    _update = Timer.periodic(const Duration(minutes: 5), (_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active == _active) return;
    _active = active;
    if (active) {
      _resume();
    } else {
      _update?.cancel();
      _player.suspend();
      if (_ready) _call('radarPause()');
    }
  }

  Future<void> _locate() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const FormatException(
          'Activez la localisation pour vous situer.',
        );
      }
      var permission = await Geolocator.checkPermission();
      if (!mounted) return;
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        throw const FormatException(
          'Localisation non autorisée. La carte reste accessible.',
        );
      }
      if (!mounted) return;
      final fix = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted || !_active) return;
      _position = [fix.longitude, fix.latitude];
      await _call('radarLocate(${jsonEncode(_position)})');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is FormatException ? e.message : 'Position indisponible.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _settings() {
    if (_player.playing) _player.toggle();
    showRideSheet<void>(
      context: context,
      builder: (_) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const RideSheetHeader(
              title: 'Lire le radar',
              icon: Icons.radar_rounded,
            ),
            RadarSettings(
              value: _player.opacity,
              onChanged: (value) {
                _player.opacity = value;
                _call('radarOpacity($value)');
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _version++;
    _active = false;
    WidgetsBinding.instance.removeObserver(this);
    _client.close();
    _timeout?.cancel();
    _update?.cancel();
    _player.dispose();
    super.dispose();
  }

  Widget _map(int version) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        InAppWebView(
          key: ValueKey(version),
          initialUrlRequest: URLRequest(url: WebUri(_url)),
          initialSettings: InAppWebViewSettings(
            webViewAssetLoader: WebViewAssetLoader(
              pathHandlers: [AssetsPathHandler(path: '/assets/')],
            ),
            javaScriptBridgeEnabled: false,
            allowFileAccess: false,
            allowContentAccess: false,
            useShouldOverrideUrlLoading: true,
            supportZoom: false,
            disableContextMenu: true,
          ),
          shouldOverrideUrlLoading: (_, action) async =>
              action.request.url.toString() == _url
              ? NavigationActionPolicy.ALLOW
              : NavigationActionPolicy.CANCEL,
          onLoadStop: (web, url) {
            if (url.toString() == _url) _open(web, version);
          },
          onReceivedError: (_, request, error) {
            if (request.isForMainFrame == true) _fail(version);
          },
          onRenderProcessGone: (_, _) => _fail(version),
          onConsoleMessage: (_, message) => _message(version, message.message),
        ),
        if (!_ready)
          ColoredBox(
            color: colors.primary,
            child: const Center(child: CircularProgressIndicator()),
          ),
        if (_ready) ...[
          Positioned(
            top: 8,
            left: 12,
            right: 12,
            child: ListenableBuilder(
              listenable: _player,
              builder: (_, _) {
                final loading = _player.loading || _player.shown == null;
                final missing =
                    _player.failed || _player.timeline?.expired == true;
                final text = missing
                    ? 'Radar indisponible · Réessayer'
                    : loading
                    ? 'Chargement du radar…'
                    : _loadingTrack
                    ? 'Chargement du tracé…'
                    : _noTrack
                    ? 'Tracé incomplet · Réessayer'
                    : null;
                if (text == null) return const SizedBox.shrink();
                return Center(
                  child: Material(
                    color: colors.primaryContainer,
                    elevation: 3,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      onTap: missing
                          ? () => _refresh(force: true)
                          : _noTrack
                          ? _route
                          : null,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Text(
                          text,
                          style: TextStyle(
                            color: missing ? colors.tertiary : colors.onPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: Material(
              elevation: 3,
              color: colors.primaryContainer,
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: 'Me situer sur la carte',
                onPressed: _locating ? null : _locate,
                icon: _locating
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location_rounded),
              ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 23;
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Radar météo',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (widget.title.isNotEmpty && !largeText)
              Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.onPrimaryContainer),
              ),
          ],
        ),
        actions: [
          if (_ready && _error == null)
            IconButton(
              icon: const Icon(Icons.center_focus_strong_rounded),
              tooltip: 'Recentrer la carte',
              onPressed: () => _call('radarFit()'),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _error != null
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 14,
                    children: [
                      Icon(
                        Icons.cloud_off_outlined,
                        size: 40,
                        color: c.secondary,
                      ),
                      Text(_error!, textAlign: TextAlign.center),
                      if (RideMap.supported)
                        FilledButton.icon(
                          onPressed: () => setState(_start),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Réessayer'),
                        ),
                      const RadarCredits(),
                    ],
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, box) {
                  final side = box.maxWidth >= 620 && box.maxHeight < 540;
                  return Flex(
                    direction: side ? Axis.horizontal : Axis.vertical,
                    children: [
                      Expanded(child: _map(_version)),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: side ? box.maxHeight : box.maxHeight * .49,
                          maxWidth: side ? box.maxWidth * .44 : box.maxWidth,
                        ),
                        child: Material(
                          color: c.primaryContainer,
                          child: SingleChildScrollView(
                            child: ListenableBuilder(
                              listenable: _player,
                              builder: (_, _) => _player.timeline == null
                                  ? const RadarCredits()
                                  : RadarControls(
                                      player: _player,
                                      refresh: () => _refresh(force: true),
                                      settings: _settings,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}
