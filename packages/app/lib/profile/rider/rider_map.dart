import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'rider_atlas.dart';

class RiderMap extends StatefulWidget {
  final RiderAtlas atlas;
  final int? recording;
  final String title;

  const RiderMap({
    super.key,
    required this.atlas,
    this.recording,
    this.title = 'Toutes mes routes',
  });

  @override
  State<RiderMap> createState() => _RiderMapState();
}

class _RiderMapState extends State<RiderMap> {
  static const _url =
      'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map/rider.html';
  static const _links = {
    'https://openfreemap.org/',
    'https://openmaptiles.org/',
    'https://www.openstreetmap.org/copyright',
    'https://www.mapzen.com/',
  };
  Timer? _timer;
  bool _ready = false;
  bool _offline = !RideMap.supported;
  InAppWebViewController? _web;
  final _transform = TransformationController();

  @override
  void initState() {
    super.initState();
    if (!_offline) _timer = Timer(const Duration(seconds: 16), _fallback);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _transform.dispose();
    super.dispose();
  }

  void _fallback() {
    _timer?.cancel();
    if (mounted && !_offline) setState(() => _offline = true);
  }

  Future<void> _open(InAppWebViewController web, WebUri? url) async {
    if (url.toString() != _url || _offline || !mounted) return;
    _web = web;
    final day = Theme.of(context).brightness == Brightness.light;
    final reduced = MediaQuery.disableAnimationsOf(context);
    try {
      // Send coordinates only. Chunk the transfer to bound WebView messages.
      await web.evaluateJavascript(source: 'resetRides()');
      final id = widget.recording;
      final lines = id == null ? widget.atlas.lines : widget.atlas.traces[id]!;
      for (final line in lines) {
        if (!mounted || _offline) return;
        final json = jsonEncode([
          for (final p in line) [p.$1, p.$2],
        ]);
        await web.evaluateJavascript(source: 'addRide($json)');
      }
      if (!mounted || _offline) return;
      await web.evaluateJavascript(source: 'openRides($day,$reduced)');
    } catch (_) {
      _fallback();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Recentrer',
            icon: const Icon(Icons.center_focus_strong_rounded),
            onPressed: () {
              if (_offline) {
                _transform.value = Matrix4.identity();
              } else {
                _web?.evaluateJavascript(source: 'fitRides()');
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (!_offline)
              InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(_url)),
                initialSettings: InAppWebViewSettings(
                  webViewAssetLoader: WebViewAssetLoader(
                    pathHandlers: [AssetsPathHandler(path: '/assets/')],
                  ),
                  allowFileAccess: false,
                  allowContentAccess: false,
                  javaScriptBridgeEnabled: false,
                  useShouldOverrideUrlLoading: true,
                  supportZoom: false,
                  disableContextMenu: true,
                ),
                onLoadStop: _open,
                onReceivedError: (_, request, error) {
                  if (request.isForMainFrame == true) _fallback();
                },
                onConsoleMessage: (_, msg) {
                  if (msg.message == 'rider:ready' && mounted) {
                    _timer?.cancel();
                    setState(() => _ready = true);
                  }
                  if (msg.message == 'rider:failed') _fallback();
                },
                shouldOverrideUrlLoading: (_, action) async {
                  final url = action.request.url.toString();
                  if (url == _url) return NavigationActionPolicy.ALLOW;
                  if (action.hasGesture == true && _links.contains(url)) {
                    await launchUrl(
                      Uri.parse(url),
                      mode: LaunchMode.externalApplication,
                    );
                  }
                  return NavigationActionPolicy.CANCEL;
                },
              ),
            if (!_ready || _offline)
              InteractiveViewer(
                transformationController: _transform,
                maxScale: 24,
                child: AtlasSketch(
                  atlas: widget.atlas,
                  recording: widget.recording,
                ),
              ),
            if (!_ready || _offline)
              Positioned(
                left: 14,
                bottom: 14,
                right: 14,
                child: Center(
                  child: Material(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      child: Text(
                        _offline
                            ? 'Tracés simplifiés · Fond indisponible'
                            : 'Chargement de la carte…',
                        textAlign: TextAlign.center,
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

class AtlasSketch extends StatelessWidget {
  final RiderAtlas atlas;
  final int? recording;
  const AtlasSketch({super.key, required this.atlas, this.recording});

  @override
  Widget build(BuildContext context) {
    final day = Theme.of(context).brightness == Brightness.light;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (_, box) {
          final projection = _Projection(atlas, recording, box.biggest);
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 1400),
            curve: Curves.easeOutCubic,
            builder: (_, value, _) => CustomPaint(
              size: box.biggest,
              painter: _AtlasPainter(projection, value, day),
            ),
          );
        },
      ),
    );
  }
}

class _Projection {
  final borders = Path();
  final roads = Path();
  final ends = <Offset>[];
  _Projection(RiderAtlas atlas, int? recording, Size size) {
    final paths = recording == null ? atlas.lines : atlas.traces[recording]!;
    if (paths.isEmpty) return;
    var left = 180.0, right = -180.0, bottom = 90.0, top = -90.0;
    for (final line in paths) {
      for (final (x, y) in line) {
        left = math.min(left, x);
        right = math.max(right, x);
        bottom = math.min(bottom, y);
        top = math.max(top, y);
      }
    }
    final k = math.cos((top + bottom) * math.pi / 360);
    final zoom = math.min(
      size.width * .74 / math.max(.0001, (right - left) * k),
      size.height * .72 / math.max(.0001, top - bottom),
    );
    Offset project(RoadPoint p) => Offset(
      size.width / 2 + (p.$1 - (right + left) / 2) * zoom * k,
      size.height / 2 - (p.$2 - (bottom + top) / 2) * zoom,
    );
    for (final ring in atlas.borders) {
      borders.addPolygon(ring.map(project).toList(), true);
    }
    for (final line in paths) {
      roads.addPolygon(line.map(project).toList(), false);
      ends.add(project(line.first));
      ends.add(project(line.last));
    }
  }
}

class _AtlasPainter extends CustomPainter {
  final _Projection view;
  final double t;
  final bool day;
  _AtlasPainter(this.view, this.t, this.day);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.clipRect(rect);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          radius: .95,
          center: const Alignment(.05, -.3),
          colors: day
              ? const [Color(0xffcdeddd), Color(0xff9ccfc9)]
              : const [Color(0xff214f51), Color(0xff071c2b)],
        ).createShader(rect),
    );
    final ink = day ? const Color(0xff105c62) : const Color(0xffb0e6dd);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: .08)
      ..strokeWidth = .7;
    for (double x = 0; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), pen);
    }
    for (double y = 0; y < size.height; y += 32) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
    }
    canvas.drawPath(
      view.borders,
      pen
        ..color = ink.withValues(alpha: .35)
        ..strokeWidth = 1.2,
    );
    final trace = day ? const Color(0xff006857) : const Color(0xff60efce);
    canvas.drawPath(
      view.roads,
      pen
        ..color = trace.withValues(alpha: .2)
        ..strokeWidth = 8,
    );
    canvas.drawPath(
      view.roads,
      pen
        ..color = trace.withValues(alpha: .6)
        ..strokeWidth = 1.2,
    );
    if (view.ends.isEmpty) return;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * t, size.height));
    canvas.drawPath(
      view.roads,
      pen
        ..strokeWidth = 3.2
        ..color = trace,
    );
    for (final p in view.ends.take(80)) {
      canvas.drawCircle(p, 4.6, Paint()..color = const Color(0xff08232a));
      canvas.drawCircle(p, 2.7, Paint()..color = const Color(0xffffb16e));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AtlasPainter old) =>
      view != old.view || t != old.t || day != old.day;
}
