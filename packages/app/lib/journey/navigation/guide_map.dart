import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'guide_pin.dart';
import 'guide_route.dart';
import 'guide_session.dart';

/// The native view remains usable while the first street tiles are loading.
class GuideMap extends StatelessWidget {
  final GuideSession session;
  final bool day, valid;
  final EdgeInsets insets;
  final List<GuidePin> pins;
  final Widget fallback;

  const GuideMap({
    super.key,
    required this.session,
    required this.day,
    required this.valid,
    required this.pins,
    required this.insets,
    required this.fallback,
  });

  @override
  Widget build(BuildContext context) => RideMap.supported
      ? _Document(
          // Never reuse a previous ride's document, even while tiles load.
          key: ValueKey((session, day)),
          view: this,
          reduced: MediaQuery.disableAnimationsOf(context),
        )
      : fallback;
}

/// State of one map document. Rotation changes the viewport without
/// re-sending the track or losing its current progress.
class GuideMapFrames {
  GuideRoute? _route;
  double _anchor = 0, _start = 0, _end = 0;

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

  Map<String, Object?> next(GuideMap view, {required bool reduced}) {
    final session = view.session;
    final route = session.current;
    final at = session.at;
    final changed = _route != route || (_anchor - at).abs() >= 1000;
    if (changed) {
      _route = route;
      _anchor = at;
      _start = math.max(0, at - 3000);
      _end = math.min(route.length, at + 4000);
    }
    final fix = session.fix;
    final padding = view.insets;
    return {
      'insets': [padding.left, padding.top, padding.right, padding.bottom],
      'day': view.day,
      'valid': view.valid && fix != null,
      'reduced': reduced,
      'center': (fix?.point ?? route.path.first).coordinates,
      'heading': fix == null
          ? route.path.first.heading(route.point(25))
          : session.heading,
      'range': session.off
          ? (session.gap + 120).clamp(240, 1100)
          : session.until.clamp(160, 450),
      'progress': (at - _start) / (_end - _start),
      'link': session.connector != null,
      if (changed) 'route': _slice(route, _start, _end),
      if (changed)
        'resume': session.connector == null
            ? []
            : _slice(
                session.original,
                session.returnAt,
                math.min(session.original.length, session.returnAt + 4000),
              ),
      if (view.valid && !session.off && !session.arrived) ...{
        'turn': route.point(session.next.at).coordinates,
        'direction': session.next.direction.name,
      },
      // Never pass account IDs, full names, session keys or photo URLs.
      'pins': [
        for (final pin in view.pins.take(32))
          [pin.point.coordinates, pin.kind, pin.mapLabel],
      ],
    };
  }
}

class _Document extends StatefulWidget {
  final GuideMap view;
  final bool reduced;
  const _Document({
    required super.key,
    required this.view,
    required this.reduced,
  });

  @override
  State<_Document> createState() => _DocumentState();
}

class _DocumentState extends State<_Document> {
  static const _url =
      'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map/guide.html';
  static const _credits = {
    'https://openfreemap.org/',
    'https://openmaptiles.org/',
    'https://www.openstreetmap.org/copyright',
    'https://www.mapzen.com/',
  };
  InAppWebViewController? _web;
  late final Timer _timeout;
  bool _ready = false, _failed = false;
  bool _sending = false, _dirty = false;
  final _frames = GuideMapFrames();
  String? _lastFrame;

  @override
  void initState() {
    super.initState();
    _timeout = Timer(const Duration(seconds: 12), _fail);
  }

  @override
  void dispose() {
    _timeout.cancel();
    super.dispose();
  }

  void _fail() {
    if (!mounted || _failed) return;
    _timeout.cancel();
    setState(() {
      _failed = true;
      _web = null;
    });
  }

  @override
  void didUpdateWidget(_Document oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Session is mutable. Reading oldWidget.session would see the new fix.
    _sync();
  }

  Future<void> _sync() async {
    final web = _web;
    if (web == null || _failed) return;
    _dirty = true;
    if (_sending) return;
    _sending = true;
    try {
      while (mounted && !_failed && _dirty) {
        _dirty = false;
        final json = jsonEncode(
          _frames.next(widget.view, reduced: widget.reduced),
        );
        // Crew expiry, the ETA and GPS callbacks can coincide. A timer tick
        // alone need not cause WebView work or redraw an unchanged overlay.
        if (json == _lastFrame) continue;
        _lastFrame = json;
        final ok = await web
            .evaluateJavascript(source: 'guideUpdate($json)')
            .timeout(const Duration(seconds: 4));
        if (ok != true) _fail();
      }
    } catch (_) {
      _fail();
    } finally {
      _sending = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.view.fallback;
    return Stack(
      fit: StackFit.expand,
      children: [
        InAppWebView(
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
          shouldOverrideUrlLoading: (_, action) async {
            final url = action.request.url.toString();
            if (url == _url) return NavigationActionPolicy.ALLOW;
            if (mounted &&
                action.hasGesture == true &&
                _credits.contains(url)) {
              await launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              );
            }
            return NavigationActionPolicy.CANCEL;
          },
          onLoadStop: (web, url) async {
            if (!mounted || _failed || _web != null || url.toString() != _url) {
              return;
            }
            _web = web;
            await _sync();
          },
          onReceivedError: (_, request, error) {
            if (request.isForMainFrame == true) _fail();
          },
          onConsoleMessage: (_, message) {
            if (!mounted || _failed) return;
            if (message.message == 'guide:failed') {
              _fail();
            } else if (message.message == 'guide:ready' && !_ready) {
              _timeout.cancel();
              setState(() => _ready = true);
            }
          },
        ),
        if (!_ready)
          ColoredBox(
            color: widget.view.day
                ? const Color(0xfff8fbf8)
                : const Color(0xff061117),
            child: widget.view.fallback,
          ),
      ],
    );
  }
}
