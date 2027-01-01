import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/journey/map_palette.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/profile/rider/rider_map.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'library.dart';
import 'field_layers.dart';
import 'pack.dart';

Future<void> showOfflineLayers(
  BuildContext context,
  FieldLayers layers,
  Future<void> Function() preview,
) => showRideSheet<void>(
  context: context,
  contentPadding: EdgeInsets.zero,
  builder: (_) => LayerPanel(layers: layers, preview: preview),
);

class OfflineMap extends StatefulWidget {
  final OfflineLibrary library;
  final Pack pack;
  final int index;
  final RiderAtlas atlas;
  final List? focus;
  const OfflineMap({
    super.key,
    required this.library,
    required this.pack,
    required this.index,
    required this.atlas,
    this.focus,
  });
  @override
  State<OfflineMap> createState() => _OfflineMapState();
}

class _OfflineMapState extends State<OfflineMap> {
  static const _url =
      'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map/offline.html';
  final _transform = TransformationController();
  InAppWebViewController? _web;
  Timer? _timer;
  bool _ready = false;
  late final _layers = FieldLayers(
    widget.library.root,
    widget.pack,
    widget.pack.steps[widget.index]['activity'] ??
        widget.pack.data['activity'] ??
        'moto',
  );
  Future<void> _preview() async {
    if (!mounted || widget.library.closed || _fallback) return;
    final script = await _layers.script(
      Theme.of(context).brightness == Brightness.light,
    );
    if (mounted && !widget.library.closed && !_fallback) {
      try {
        await _web?.evaluateJavascript(source: script);
      } catch (_) {}
    }
  }

  Future<void> _restoreLayers() async {
    await _layers.read();
    await _preview();
  }

  late bool _fallback = !RideMap.supported || widget.pack.map['vector'] < 7;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_position);
    if (!_fallback) _timer = Timer(const Duration(seconds: 12), _fail);
  }

  @override
  void dispose() {
    widget.library.removeListener(_position);
    _timer?.cancel();
    _transform.dispose();
    super.dispose();
  }

  void _fail() {
    _timer?.cancel();
    _web = null;
    if (mounted) setState(() => _fallback = true);
  }

  List<double>? get _fix {
    final log = widget.library.active;
    if (log == null || log.event != widget.pack.id || log.fixes.isEmpty) {
      return null;
    }
    final p = log.fixes.last;
    if (DateTime.now().millisecondsSinceEpoch - p.first > 60000) return null;
    return [p[1] / 1e5, p[2] / 1e5];
  }

  Future<void> _call(String code) async {
    try {
      await _web?.evaluateJavascript(source: code);
    } catch (_) {
      if (mounted) _fail();
    }
  }

  void _position() {
    if (!mounted || !_ready || _fallback) return;
    unawaited(_call('savedPosition(${jsonEncode(_fix)})'));
    setState(() {});
  }

  Future<void> _load(InAppWebViewController web, WebUri? url) async {
    if (!mounted || url.toString() != _url || _fallback) return;
    _web = web;
    final day = Theme.of(context).brightness == Brightness.light;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final tiles = widget.pack.map;
    final palette = jsonEncode(mapPalette(Theme.of(context).colorScheme)?.web);
    await _call(
      'lines=[];fuel=${jsonEncode([for (final s in widget.pack.stations) s['point']])}',
    );
    for (final line in widget.atlas.lines) {
      if (!mounted || _fallback) return;
      await _call('lines.push([])');
      for (int start = 0; start < line.length; start += 1500) {
        if (!mounted || _fallback) return;
        final chunk = [
          for (final p in line.skip(start).take(1500)) [p.$1, p.$2],
        ];
        await _call('lines[lines.length-1].push(...${jsonEncode(chunk)})');
      }
    }
    await _call(
      "openSaved($day,${tiles['vector']},${tiles['terrain']},$reduced,$palette)",
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.pack.steps[widget.index]['name'],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_ready && !_fallback)
            IconButton(
              tooltip: 'Choisir les couches',
              icon: const Icon(Icons.layers_outlined),
              onPressed: () => showOfflineLayers(context, _layers, _preview),
            ),
          if (_ready && !_fallback && _fix != null)
            IconButton(
              tooltip: 'Ma position',
              onPressed: () => _call('focusSaved(${jsonEncode(_fix)})'),
              icon: const Icon(Icons.my_location),
            ),
          IconButton(
            tooltip: 'Cadrer le tracé',
            onPressed: () {
              _transform.value = Matrix4.identity();
              if (!_fallback) _call('fitSaved()');
            },
            icon: const Icon(Icons.center_focus_strong),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (!_fallback)
              InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(_url)),
                initialSettings: InAppWebViewSettings(
                  webViewAssetLoader: WebViewAssetLoader(
                    pathHandlers: [AssetsPathHandler(path: '/assets/')],
                  ),
                  javaScriptBridgeEnabled: true,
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
                onWebViewCreated: (controller) {
                  controller.addJavaScriptHandler(
                    handlerName: 'offlineTile',
                    callback: (JavaScriptHandlerFunctionData data) async {
                      if (!mounted ||
                          widget.library.closed ||
                          !data.isMainFrame ||
                          data.requestUrl.toString() != _url ||
                          data.args.length != 1 ||
                          data.args.first is! String) {
                        return null;
                      }
                      return widget.pack.tile(data.args.first);
                    },
                  );
                },
                shouldOverrideUrlLoading: (_, a) async {
                  final url = a.request.url.toString();
                  if (url == _url) return NavigationActionPolicy.ALLOW;
                  if (a.hasGesture == true &&
                      const {
                        'https://openfreemap.org/',
                        'https://openmaptiles.org/',
                        'https://www.openstreetmap.org/copyright',
                        'https://www.mapzen.com/',
                      }.contains(url)) {
                    await launchUrl(
                      Uri.parse(url),
                      mode: LaunchMode.externalApplication,
                    );
                  }
                  return NavigationActionPolicy.CANCEL;
                },
                onLoadStop: _load,
                onReceivedError: (_, request, error) {
                  if (request.isForMainFrame == true) _fail();
                },
                onConsoleMessage: (_, msg) {
                  if (!mounted) return;
                  if (msg.message == 'offline:failed') _fail();
                  if (msg.message == 'offline:ready') {
                    _timer?.cancel();
                    _ready = true;
                    unawaited(_restoreLayers());
                    _position();
                    if (widget.focus != null) {
                      _call('focusSaved(${jsonEncode(widget.focus)})');
                    }
                  }
                },
              ),
            if (!_ready || _fallback)
              InteractiveViewer(
                transformationController: _transform,
                maxScale: 24,
                child: AtlasSketch(atlas: widget.atlas),
              ),
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: IgnorePointer(
                child: Center(
                  child: Material(
                    borderRadius: BorderRadius.circular(20),
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      child: Text(
                        _fallback
                            ? 'Tracé seul · Fond indisponible'
                            : _ready
                            ? 'Hors connexion · Carte locale'
                            : 'Ouverture de la carte…',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
