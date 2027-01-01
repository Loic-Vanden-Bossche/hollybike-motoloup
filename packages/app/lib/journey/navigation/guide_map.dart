import 'package:hollybike/offline/field_layers.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/journey/map_palette.dart';
import 'package:hollybike/offline/guide_pack.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'drive_radar.dart';
import 'guide_pin.dart';
import 'guide_route.dart';
import 'guide_session.dart';

/// The native view remains usable while the first street tiles are loading.
class GuideMap extends StatelessWidget {
  final GuideSession session;
  final ColorScheme? clubColors;
  final bool day, valid, radar, online;
  final GuidePack? saved;
  final EdgeInsets insets;
  final List<GuidePin> pins;
  final Widget fallback;
  final ValueChanged<bool>? onMapUnavailable;

  const GuideMap({
    super.key,
    required this.session,
    this.clubColors,
    required this.day,
    required this.valid,
    required this.pins,
    required this.insets,
    required this.fallback,
    this.radar = false,
    this.online = true,
    this.saved,
    this.onMapUnavailable,
  });

  @override
  Widget build(BuildContext context) {
    if (!RideMap.supported) return fallback;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final zoom = saved?.zoom(session.camera(valid: valid).center);
    final local = zoom == null
        ? fallback
        : GuideMapHost(
            key: ValueKey((session, day, mapPalette(clubColors), saved, zoom)),
            fallback: fallback,
            retry: false,
            builder: (ready, failed) => _Document(
              view: this,
              reduced: reduced,
              localZoom: zoom,
              onReady: ready,
              onFailure: failed,
            ),
          );
    if (!online) return local;
    return GuideMapHost(
      // Never reuse a previous ride's document, even while tiles load.
      key: ValueKey((session, day, mapPalette(clubColors))),
      fallback: fallback,
      recovery: local,
      onMapUnavailable: onMapUnavailable,
      builder: (ready, failed) => _Document(
        view: this,
        reduced: reduced,
        onReady: ready,
        onFailure: failed,
      ),
    );
  }
}

/// Keep the interactive route visible through transient mobile network
/// failures. Each attempt owns a fresh WebView and a full first track frame.
class GuideMapHost extends StatefulWidget {
  final Widget fallback;
  final Widget? recovery;
  final bool retry;
  final Widget Function(VoidCallback ready, VoidCallback failed) builder;
  final ValueChanged<bool>? onMapUnavailable;
  const GuideMapHost({
    super.key,
    required this.fallback,
    required this.builder,
    this.recovery,
    this.retry = true,
    this.onMapUnavailable,
  });

  @override
  State<GuideMapHost> createState() => _GuideMapHostState();
}

class _GuideMapHostState extends State<GuideMapHost> {
  static const _delays = [10, 30, 120];
  late Timer _timer;
  int _attempt = 0, _retries = 0;
  bool _ready = false, _waiting = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _waiting = false;
    final attempt = ++_attempt;
    _timer = Timer(const Duration(seconds: 12), () => _fail(attempt));
  }

  void _fail(int attempt) {
    if (!mounted || attempt != _attempt || _waiting) return;
    _timer.cancel();
    final notify = _ready || _retries == 0;
    setState(() {
      _ready = false;
      _waiting = true;
    });
    if (widget.retry && _retries < _delays.length) {
      final delay = Duration(seconds: _delays[_retries++]);
      _timer = Timer(delay, () => setState(_start));
    }
    if (notify) widget.onMapUnavailable?.call(true);
  }

  void _show(int attempt) {
    if (!mounted || attempt != _attempt || _waiting || _ready) return;
    _timer.cancel();
    setState(() => _ready = true);
    // A flapping connection must not keep restarting a heavy renderer.
    if (_retries > 0) {
      _timer = Timer(const Duration(minutes: 1), () => _retries = 0);
    }
    widget.onMapUnavailable?.call(false);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!_waiting)
          KeyedSubtree(
            key: ValueKey(attempt),
            child: widget.builder(() => _show(attempt), () => _fail(attempt)),
          ),
        // Don't open a second renderer on healthy starts. Keep downloaded
        // streets visible during a bounded retry of the online map.
        if (!_ready)
          _retries > 0 ? widget.recovery ?? widget.fallback : widget.fallback,
      ],
    );
  }
}

/// State of one map document. Rotation changes the viewport without
/// re-sending the track or losing its current progress.
class GuideMapFrames {
  GuideRoute? _route;
  double _anchor = 0, _start = 0, _end = 0;
  String? _lastFrame;

  // A GPX can contain 90,000 points. Rebuild only the local window at
  // kilometre intervals and send just the progress fraction on other fixes.
  List<List<double>> _slice(GuideRoute route, double start, double end) {
    if (start >= end) return [];
    final first = route.segment(start) + 1;
    final last = route.segment(end);
    final step = math.max(1, ((last - first + 1) / 1500).ceil());
    return [
      route.point(start).coordinates,
      for (var i = first; i <= last && route.distances[i] < end; i += step)
        route.path[i].coordinates,
      route.point(end).coordinates,
    ];
  }

  Map<String, Object?> next(
    GuideMap view, {
    required bool reduced,
    int? localZoom,
  }) {
    final session = view.session;
    final route = session.current;
    final at = session.at;
    final initial = _route == null;
    final changed = _route != route || (_anchor - at).abs() >= 1000;
    if (changed) {
      _route = route;
      _anchor = at;
      _start = math.max(0, at - 3000);
      _end = math.min(route.length, at + 4000);
    }
    final valid =
        view.valid && !session.awaitingFix && !session.checkingDirection;
    final camera = session.camera(valid: valid);
    final padding = view.insets;
    return {
      'insets': [padding.left, padding.top, padding.right, padding.bottom],
      'day': view.day,
      if (initial) 'club': ?mapPalette(view.clubColors)?.web,
      if (localZoom != null)
        'saved': {'vector': localZoom, 'terrain': view.saved!.terrain},
      'valid': valid,
      'reduced': reduced,
      'center': camera.center.coordinates,
      'heading': camera.heading,
      'range': camera.range,
      'aligned': camera.aligned,
      'approach': ?camera.approach?.coordinates,
      'progress': (at - _start) / (_end - _start),
      'link': session.connector != null,
      if (changed) 'route': _slice(route, _start, _end),
      if (changed)
        'resume': session.connector == null
            ? []
            : _slice(
                session.itinerary,
                session.returnAt,
                math.min(session.itinerary.length, session.returnAt + 4000),
              ),
      if (valid && !session.off && !session.arrived) ...{
        'turn': route.point(session.next.at).coordinates,
        'direction': session.next.direction.name,
      },
      // Never pass account IDs, full names, session keys or photo URLs.
      'pins': [
        if (valid)
          for (final pin in view.pins.take(32))
            [pin.point.coordinates, pin.kind, pin.mapLabel],
      ],
    };
  }

  // Compare transient state independently of the one-shot GPX payload. A
  // stationary fix or an ETA tick must not cross the bridge a second time.
  String? script(GuideMap view, {required bool reduced, int? localZoom}) {
    final data = next(view, reduced: reduced, localZoom: localZoom);
    final route = data.remove('route'), resume = data.remove('resume');
    final club = data.remove('club');
    final current = jsonEncode(data);
    if (route == null && current == _lastFrame) return null;
    _lastFrame = current;
    final json = route == null
        ? current
        : jsonEncode({
            ...data,
            'club': ?club,
            'route': route,
            'resume': resume,
          });
    return 'guideUpdate($json)';
  }
}

class _Document extends StatefulWidget {
  final GuideMap view;
  final bool reduced;
  final int? localZoom;
  final VoidCallback onReady, onFailure;
  const _Document({
    required this.view,
    required this.reduced,
    this.localZoom,
    required this.onReady,
    required this.onFailure,
  });

  @override
  State<_Document> createState() => _DocumentState();
}

class _DocumentState extends State<_Document> with WidgetsBindingObserver {
  static const _base =
      'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map';
  bool get _offline => widget.localZoom != null;
  String get _url =>
      _offline ? '$_base/guide_offline.html' : '$_base/guide.html';
  static const _credits = {
    'https://openfreemap.org/',
    'https://openmaptiles.org/',
    'https://www.openstreetmap.org/copyright',
    'https://github.com/tilezen/joerd/blob/master/docs/attribution.md',
    'https://www.rainviewer.com/',
  };
  InAppWebViewController? _web;
  bool _failed = false;
  bool _sending = false, _dirty = false;
  bool _paused = false;
  final _frames = GuideMapFrames();
  bool _ready = false;
  late final _radar = DriveRadar(_sendRadar);

  void _syncRadar() {
    _radar.active =
        !_offline && _ready && !_paused && !_failed && widget.view.radar;
  }

  // Radar data never blocks a position update or the fallback trace.
  Future<void> _layers() async {
    final source = widget.view.saved;
    if (!_offline || source == null || !source.available) return;
    final web = _web, day = widget.view.day;
    try {
      final layers = FieldLayers(
        source.library.root,
        source.pack,
        widget.view.session.original.activity,
      );
      await layers.read();
      final script = await layers.script(day, guide: true);
      if (mounted && source.available && web == _web) {
        await web?.evaluateJavascript(source: script);
      }
    } catch (_) {
      // Optional layers must not delay the next navigation fix.
    }
  }

  Future<void> _sendRadar(Map<String, Object>? value) async {
    try {
      await _web?.evaluateJavascript(
        source: 'syncDriveRadar(${jsonEncode(value)})',
      );
    } catch (_) {
      // The WebView may be unavailable during a renderer change.
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _paused =
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _radar.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final pause = state != AppLifecycleState.resumed;
    if (_paused == pause) return;
    _paused = pause;
    unawaited(_visibility());
  }

  // Keep the loaded document and its tiles. The navigation service does not
  // need a running WebView while the screen is locked.
  Future<void> _visibility() async {
    final web = _web;
    if (web == null) return;
    try {
      if (_paused) {
        _syncRadar();
        await web.pause();
      } else {
        await web.resume();
        if (!mounted || web != _web) return;
        _syncRadar();
        await _sync();
      }
    } catch (_) {
      // The platform view may already be detached.
    }
  }

  void _fail() {
    if (!mounted || _failed) return;
    _failed = true;
    _radar.dispose();
    _web = null;
    widget.onFailure();
  }

  @override
  void didUpdateWidget(_Document oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.view.radar != oldWidget.view.radar) _syncRadar();
    // Session is mutable. Reading oldWidget.session would see the new fix.
    scheduleMicrotask(_sync);
  }

  Future<void> _sync() async {
    final web = _web;
    if (!mounted || web == null || _failed || _paused) return;
    _dirty = true;
    if (_sending) return;
    _sending = true;
    try {
      while (mounted && !_failed && !_paused && _dirty) {
        _dirty = false;
        final script = _frames.script(
          widget.view,
          reduced: widget.reduced,
          localZoom: widget.localZoom,
        );
        if (script == null) continue;
        final ok = await web
            .evaluateJavascript(source: script)
            .timeout(const Duration(seconds: 4));
        if (ok != true && !_paused) _fail();
      }
    } catch (_) {
      if (!_paused) _fail();
    } finally {
      _sending = false;
    }
  }

  @override
  Widget build(BuildContext context) => InAppWebView(
    initialUrlRequest: URLRequest(url: WebUri(_url)),
    initialSettings: InAppWebViewSettings(
      webViewAssetLoader: WebViewAssetLoader(
        pathHandlers: [AssetsPathHandler(path: '/assets/')],
      ),
      domStorageEnabled: true,
      javaScriptBridgeEnabled: _offline,
      javaScriptBridgeOriginAllowList: {
        'https://appassets.androidplatform.net',
      },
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
    gestureRecognizers: {
      Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
    },
    onWebViewCreated: (controller) {
      if (!_offline) return;
      controller.addJavaScriptHandler(
        handlerName: 'offlineTile',
        callback: (JavaScriptHandlerFunctionData data) async {
          if (!mounted ||
              _failed ||
              !data.isMainFrame ||
              data.requestUrl.toString() != _url ||
              data.args.length != 1 ||
              data.args.first is! String) {
            return null;
          }
          final name = data.args.first as String;
          final view = widget.view;
          final pack = view.saved!;
          final result = await pack.tile(name);
          if (!mounted || _failed) return null;
          if (result == null &&
              name ==
                  pack.key(
                    view.session.camera(valid: view.valid).center,
                    widget.localZoom!,
                  )) {
            // Eviction of the active tile must never leave a blank street
            // layer where the GPS marker is. Next fix can try a lower zoom.
            _fail();
          }
          return result;
        },
      );
    },
    shouldOverrideUrlLoading: (_, action) async {
      final url = action.request.url.toString();
      if (url == _url) return NavigationActionPolicy.ALLOW;
      if (mounted && action.hasGesture == true && _credits.contains(url)) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
      return NavigationActionPolicy.CANCEL;
    },
    onLoadStop: (web, url) async {
      if (!mounted || _failed || _web != null || url.toString() != _url) {
        return;
      }
      _web = web;
      if (_paused) {
        await _visibility();
      } else {
        await _sync();
      }
    },
    onReceivedError: (_, request, error) {
      if (request.isForMainFrame == true) _fail();
    },
    onRenderProcessGone: (_, _) => _fail(),
    onConsoleMessage: (_, message) {
      if (!mounted || _failed) return;
      if (message.message == 'guide:failed') {
        _fail();
      } else if (message.message == 'guide:ready') {
        unawaited(_layers());
        _ready = true;
        _syncRadar();
        widget.onReady();
      }
    },
  );
}
