import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class RouteWeatherButton extends StatelessWidget {
  final EventDetails details;

  const RouteWeatherButton({super.key, required this.details});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.secondary.withValues(alpha: .09),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.secondary.withValues(alpha: .26)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RouteWeatherScreen(details: details),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            spacing: 12,
            children: [
              Icon(Icons.route_outlined, color: colors.secondary),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      'Météo sur l’itinéraire',
                      style: TextStyle(
                        color: colors.secondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Carte et prévisions à chaque passage',
                      style: TextStyle(
                        color: colors.onPrimaryContainer,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: colors.secondary),
            ],
          ),
        ),
      ),
    );
  }
}

class RouteWeatherScreen extends StatefulWidget {
  final EventDetails details;
  const RouteWeatherScreen({super.key, required this.details});

  @override
  State<RouteWeatherScreen> createState() => _RouteWeatherScreenState();
}

class _RouteWeatherScreenState extends State<RouteWeatherScreen> {
  static const _url =
      'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map/weather.html';
  static const _links = {
    'https://open-meteo.com/',
    'https://openfreemap.org/',
    'https://www.openstreetmap.org/copyright',
    'https://openmaptiles.org/',
  };
  final _client = http.Client();
  Map<String, dynamic>? _data;
  String? _error;
  Timer? _timer;
  bool _ready = false;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final version = ++_version;
    try {
      final result = await RouteWeather(_client).load(widget.details);
      if (!mounted || version != _version) return;
      setState(() => _data = result);
      _timer = Timer(
        const Duration(seconds: 15),
        () => _fail(version, 'La carte ne répond pas.'),
      );
    } on FormatException catch (error) {
      _fail(version, error.message);
    } catch (_) {
      _fail(
        version,
        'Impossible de charger la météo du parcours. Vérifiez votre connexion.',
      );
    }
  }

  void _fail(int version, String message) {
    if (!mounted || version != _version) return;
    _timer?.cancel();
    setState(() => _error = message);
  }

  Future<void> _open(
    InAppWebViewController web,
    WebUri? url,
    int version,
  ) async {
    if (!mounted || version != _version || url.toString() != _url || _ready) {
      return;
    }
    final options = {
      'day': Theme.of(context).brightness == Brightness.light,
      'reduced': MediaQuery.disableAnimationsOf(context),
    };
    try {
      final ok = await web.evaluateJavascript(
        source: 'openWeather(${jsonEncode(_data)},${jsonEncode(options)})',
      );
      if (!mounted || version != _version) return;
      if (ok == true) {
        _timer?.cancel();
        setState(() => _ready = true);
        unawaited(_places(web, version));
        return;
      }
    } catch (_) {
      // The local page can fail to start on older WebViews.
    }
    _fail(version, 'Impossible d’ouvrir la météo du parcours.');
  }

  Future<void> _places(InAppWebViewController web, int version) async {
    try {
      await for (final (i, name) in RouteWeather(_client).places(_data!)) {
        if (!mounted || _version != version || _error != null) return;
        await web.evaluateJavascript(
          source: 'setWeatherPlace($i,${jsonEncode(name)})',
        );
      }
    } catch (_) {
      // The WebView may close while a place name is pending.
    }
  }

  @override
  void dispose() {
    _client.close();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final version = _version;
    return Scaffold(
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_data != null && _error == null)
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
                onLoadStop: (web, url) => _open(web, url, version),
                onReceivedError: (_, request, error) {
                  if (request.isForMainFrame == true) {
                    _fail(version, 'Carte indisponible.');
                  }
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
                onConsoleMessage: (_, message) {
                  if (mounted &&
                      version == _version &&
                      message.message == 'weather:leave') {
                    Navigator.of(context).maybePop();
                  }
                },
              ),
            if (!_ready || _error != null) ...[
              ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 16,
                      children: [
                        if (_error == null)
                          const CircularProgressIndicator()
                        else
                          const Icon(Icons.cloud_off_rounded, size: 40),
                        Text(
                          _error ?? 'Prévisions sur l’itinéraire…',
                          textAlign: TextAlign.center,
                        ),
                        if (_error != null)
                          FilledButton.icon(
                            onPressed: () {
                              setState(() {
                                _error = null;
                                _data = null;
                                _ready = false;
                              });
                              _load();
                            },
                            icon: const Icon(Icons.refresh),
                            label: const Text('Réessayer'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const Align(
                alignment: Alignment.topLeft,
                child: Padding(padding: EdgeInsets.all(8), child: BackButton()),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
