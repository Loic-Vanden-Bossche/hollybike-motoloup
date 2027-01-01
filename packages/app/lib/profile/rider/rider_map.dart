import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'atlas_paper.dart';
import 'atlas_sketch.dart';
import 'logbook.dart';
import 'rider_atlas.dart';
import 'route_picker.dart';

export 'atlas_sketch.dart';

class RiderMap extends StatefulWidget {
  final RiderAtlas atlas;
  final Logbook book;
  final int? recording;
  final String title;
  final ValueChanged<Recording?>? onExplore, onCollect;

  const RiderMap({
    super.key,
    required this.atlas,
    required this.book,
    this.recording,
    this.title = 'Mes routes',
    this.onExplore,
    this.onCollect,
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
  late final _rides = AtlasRide.from(widget.book, widget.atlas);
  int? _selected;
  Timer? _timer;
  bool _details = false;
  bool _ready = false;
  bool _offline = !RideMap.supported;
  bool _interacting = false, _pendingReveal = false;
  int _generation = 0;
  AtlasPaper? _paper;
  Timer? _paletteTimer;
  InAppWebViewController? _web;
  final _transform = TransformationController();

  @override
  void initState() {
    super.initState();
    final index = _rides.indexWhere((r) => r.record.id == widget.recording);
    if (_rides.length == 1) {
      _selected = 0;
    } else if (index >= 0) {
      _selected = index;
    }
    // The local atlas is a fully interactive map. A national overview needs
    // neither a platform view nor the online street and terrain tiles.
    if (_selected != null && !_offline) _requestDetails();
  }

  void _requestDetails() {
    if (!RideMap.supported || _details) return;
    setState(() {
      _offline = false;
      _details = true;
    });
    _timer = Timer(const Duration(seconds: 16), _fallback);
  }

  void _reveal() {
    _timer?.cancel();
    if (_interacting) {
      _pendingReveal = true;
      return;
    }
    _pendingReveal = false;
    setState(() => _ready = true);
    _focus(restore: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final paper = AtlasPaper(Theme.of(context).colorScheme);
    if (_paper != null && _paper != paper && _details) {
      if (_ready) {
        // Coalesce the interpolated colors from AnimatedTheme into one style update.
        _paletteTimer?.cancel();
        _paletteTimer = Timer(const Duration(milliseconds: 100), () {
          if (mounted && _ready) unawaited(_recolor(paper, _generation));
        });
      } else {
        _generation++;
        _pendingReveal = false;
        _web = null;
        _timer?.cancel();
        _timer = Timer(const Duration(seconds: 16), _fallback);
      }
    }
    _paper = paper;
  }

  Future<void> _recolor(AtlasPaper paper, int generation) async {
    try {
      await _web?.evaluateJavascript(
        source: 'recolorRides(${paper.day},${jsonEncode(paper)})',
      );
    } catch (_) {
      if (generation == _generation) _fallback();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _paletteTimer?.cancel();
    _transform.dispose();
    super.dispose();
  }

  void _fallback() {
    _timer?.cancel();
    if (!mounted || _offline) return;
    setState(() {
      _generation++;
      _ready = false;
      _offline = true;
      _details = false;
      _pendingReveal = false;
      _web = null;
    });
  }

  Future<void> _open(
    InAppWebViewController web,
    WebUri? url,
    int generation,
  ) async {
    bool stale() => !mounted || _offline || _generation != generation;
    if (url.toString() != _url || stale() || _web != null) return;
    _web = web;
    final day = _paper!.day;
    final reduced = MediaQuery.disableAnimationsOf(context);
    try {
      // Send coordinates, public atlas data and temporary indices only.
      // Keep GPS breaks separate and never send ride names or server IDs.
      // Batch small segments to avoid one platform round trip per GPS break.
      // A large logbook still yields to the UI after each bounded chunk.
      final batch = StringBuffer('resetRides();');
      for (final (index, ride) in _rides.indexed) {
        for (final line in widget.atlas.traces[ride.record.id]!) {
          if (stale()) return;
          final json = jsonEncode([
            for (final p in line) [p.$1, p.$2],
          ]);
          batch.write('addRide($index,$json);');
          if (batch.length >= 64000) {
            await web.evaluateJavascript(source: batch.toString());
            batch.clear();
          }
        }
      }
      if (!stale() && batch.isNotEmpty) {
        await web.evaluateJavascript(source: batch.toString());
      }
      if (!stale()) {
        final passes = [
          for (final (index, ride) in _rides.indexed)
            for (final place in ride.places)
              if (place.point case final p?) [index, place.name, p.$1, p.$2],
        ];
        final paper = jsonEncode({
          'colors': _paper,
          'tones': widget.atlas.departmentTones,
          'visits': [
            for (final ride in _rides)
              [
                for (final place in ride.places)
                  if (place.kind == PlaceKind.department) place.name,
              ],
          ],
        });
        // The large, static part was already encoded in RiderAtlas.build's
        // worker. A focus change sends only a temporary ride index.
        await web.evaluateJavascript(
          source:
              'openRides($day,$reduced,$_selected,${jsonEncode(passes)},'
              '$paper,${widget.atlas.departmentPolygons})',
        );
      }
    } catch (_) {
      if (!stale()) _fallback();
    }
  }

  Future<void> _focus({bool restore = false}) async {
    if (!_ready) {
      _transform.value = Matrix4.identity();
      return;
    }
    final generation = _generation;
    try {
      final matrix = _transform.value;
      final scale = matrix.getMaxScaleOnAxis();
      final offset = matrix.getTranslation();
      final viewport = restore && scale > 1
          ? ',${jsonEncode([scale, offset.x, offset.y])}'
          : '';
      await _web?.evaluateJavascript(source: 'showRide($_selected$viewport)');
    } catch (_) {
      if (generation == _generation) _fallback();
    }
  }

  void _select(int? index) {
    if (index != null && (index < 0 || index >= _rides.length)) return;
    if (_ready) _transform.value = Matrix4.identity();
    setState(() => _selected = index);
    _focus();
    if (index != null && !_offline) _requestDetails();
  }

  Future<void> _choose() async {
    final index = await showRideSheet<int>(
      context: context,
      builder: (_) => RoutePicker(routes: _rides, selected: _selected),
    );
    if (mounted && index != null) _select(index);
  }

  Widget _map(int generation) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_details)
          InAppWebView(
            key: ValueKey(generation),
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
            onLoadStop: (web, url) => _open(web, url, generation),
            onReceivedError: (_, request, error) {
              if (generation == _generation && request.isForMainFrame == true) {
                _fallback();
              }
            },
            onConsoleMessage: (_, msg) {
              if (!mounted || generation != _generation) return;
              final message = msg.message;
              if (message == 'rider:ready' && !_ready) {
                _reveal();
              } else if (message == 'rider:failed') {
                _fallback();
              } else if (_ready && message.startsWith('rider:select:')) {
                final index = int.tryParse(
                  message.substring('rider:select:'.length),
                );
                if (index != null) _select(index);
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
          ),
        // Wait for the first complete frame, then gently reveal the streets.
        // The same atlas remains usable if tiles or WebGL are unavailable.
        IgnorePointer(
          key: const ValueKey('atlas'),
          ignoring: _ready,
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context) || _offline
                ? Duration.zero
                : const Duration(milliseconds: 260),
            child: _ready
                ? null
                : InteractiveViewer(
                    transformationController: _transform,
                    onInteractionStart: (_) => _interacting = true,
                    onInteractionEnd: (_) {
                      _interacting = false;
                      if (_pendingReveal) {
                        _reveal();
                      } else if (!_offline &&
                          _transform.value.getMaxScaleOnAxis() > 1.2) {
                        _requestDetails();
                      }
                    },
                    maxScale: 24,
                    child: AtlasSketch(
                      atlas: widget.atlas,
                      paintSheet: false,
                      recording: _selected == null
                          ? null
                          : _rides[_selected!].record.id,
                      onSelect: (id) =>
                          _select(_rides.indexWhere((r) => r.record.id == id)),
                    ),
                  ),
          ),
        ),
        // The paper stays still over both renderers, including during pinches.
        IgnorePointer(
          key: const ValueKey('paper'),
          child: RepaintBoundary(
            child: CustomPaint(painter: AtlasSheet(_paper!)),
          ),
        ),
        if (_offline && RideMap.supported)
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(26),
                child: TextButton.icon(
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text(
                    'Recharger le fond de carte',
                    textAlign: TextAlign.center,
                  ),
                  onPressed: _requestDetails,
                ),
              ),
            ),
          ),
        if (_details && !_ready)
          const Align(
            alignment: Alignment.topCenter,
            child: LinearProgressIndicator(
              minHeight: 2,
              semanticsLabel: 'Chargement des détails de la carte',
            ),
          ),
      ],
    );
  }

  Widget _panel() {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final landscape = MediaQuery.sizeOf(context).height < 400;
    final index = _selected;
    final trip = index == null ? null : _rides[index];
    final record = trip?.record;
    final more = _rides.length > 1;
    final meters = _rides.fold<int>(0, (m, r) => m + (r.record.meters ?? 0));
    final summary = [
      '${_rides.length} trajets',
      if (_rides.every((r) => r.record.meters != null)) kilometers(meters),
    ].join(' · ');
    void move(int delta) =>
        _select(((index ?? (delta > 0 ? -1 : 0)) + delta) % _rides.length);
    return Material(
      color: c.primaryContainer,
      child: GestureDetector(
        onHorizontalDragEnd: !more
            ? null
            : (details) {
                final v = details.primaryVelocity ?? 0;
                if (v.abs() > 150) move(v < 0 ? 1 : -1);
              },
        child: SingleChildScrollView(
          key: ValueKey(index == null),
          padding: landscape
              ? const EdgeInsets.fromLTRB(12, 2, 12, 8)
              : const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: landscape ? 4 : 8,
            children: [
              if (index != null && more)
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          icon: const Icon(Icons.layers_outlined, size: 18),
                          onPressed: () => _select(null),
                          label: LayoutBuilder(
                            builder: (_, box) => Text(
                              box.maxWidth >=
                                      MediaQuery.textScalerOf(context)
                                          .scale(112)
                                  ? 'Vue d’ensemble'
                                  : 'Tous',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              semanticsLabel: 'Vue d’ensemble',
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Trajet précédent',
                      onPressed: () => move(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Text(
                      '${index + 1} / ${_rides.length}',
                      style: theme.textTheme.labelMedium,
                    ),
                    IconButton(
                      tooltip: 'Trajet suivant',
                      onPressed: () => move(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                child: Semantics(
                  key: ValueKey(index),
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 5,
                    children: [
                      Text(
                        record?.title ?? summary,
                        style: landscape
                            ? theme.textTheme.titleSmall
                            : theme.textTheme.titleMedium,
                      ),
                      Text(
                        trip?.summary ??
                            'Touchez un tracé pour retrouver la balade.',
                        style: TextStyle(color: c.onPrimaryContainer),
                      ),
                      if (trip?.bike case final bike?)
                        Text(
                          bike,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: c.secondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: record == null
                    ? _choose
                    : () => Navigator.pop(context, record),
                icon: Icon(
                  record == null
                      ? Icons.list_alt_rounded
                      : Icons.arrow_forward_rounded,
                ),
                label: Text(
                  record == null
                      ? 'Choisir un trajet'
                      : record.id < 0
                      ? 'Ouvrir ma balade'
                      : record.event != null
                      ? 'Voir la sortie'
                      : 'Détails du trajet',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.onExplore != null)
            GlassPopupMenuButton<String>(
              tooltip: 'Mon atelier',
              icon: const Icon(Icons.add_road_rounded),
              onSelected: (action) {
                final record = selected == null
                    ? _rides.firstOrNull?.record
                    : _rides[selected].record;
                if (action == 'explore') {
                  widget.onExplore?.call(record);
                } else {
                  widget.onCollect?.call(record);
                }
              },
              itemBuilder: (_) => [
                glassPopupMenuItem(
                  value: 'explore',
                  label: 'Explorer de nouvelles routes',
                  icon: Icons.explore_outlined,
                ),
                glassPopupMenuItem(
                  value: 'collect',
                  label: 'Collections',
                  icon: Icons.bookmarks_outlined,
                ),
              ],
            ),
          if (!_details && !_offline)
            IconButton(
              tooltip: 'Détails des routes',
              icon: const Icon(Icons.layers_outlined),
              onPressed: _requestDetails,
            ),
          if (_rides.length > 1)
            IconButton(
              tooltip: 'Rechercher un trajet',
              icon: const Icon(Icons.search_rounded),
              onPressed: _choose,
            ),
          IconButton(
            tooltip: 'Recentrer',
            icon: const Icon(Icons.center_focus_strong_rounded),
            onPressed: _focus,
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, bounds) {
            final wide =
                bounds.maxWidth > 580 && bounds.maxWidth > bounds.maxHeight;
            return Flex(
              direction: wide ? Axis.horizontal : Axis.vertical,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _map(_generation)),
                ConstrainedBox(
                  constraints: wide
                      ? BoxConstraints.tightFor(width: bounds.maxWidth * .46)
                      : BoxConstraints(
                          maxHeight:
                              bounds.maxHeight * (selected == null ? .42 : .5),
                        ),
                  child: _panel(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
