import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:hollybike/offline/tiles.dart' show Fetch, PublicFiles, tileHost;
import 'package:material_ui/material_ui.dart';
import 'package:vector_tile/vector_tile.dart'
    show VectorTile, VectorTileGeomType;

import '../film/film_path.dart' show world;
import '../map_palette.dart';
import 'preview_cache.dart';

part 'preview_gallery.dart';
part 'preview_tiles.dart';
part 'preview_painter.dart';

typedef PreviewLines = List<List<List<double>>>;
typedef PreviewTileKey = ({int x, int y, int z});

/// A north-up, non-interactive preview. The trace stays on this device. Only
/// the few public, coarse map tiles intersecting the viewport are requested.
class RoutePreview extends StatelessWidget {
  final PreviewLines lines;
  final PreviewLines plan, history;
  final List<List<double>> markers;
  final bool dashed;
  final bool compact;

  /// Never request tiles while reviewing a private track for sharing.
  final bool cacheOnly;
  final PreviewTiles? tiles;
  final String? cacheKey;

  const RoutePreview({
    super.key,
    required this.lines,
    this.plan = const [],
    this.history = const [],
    this.dashed = false,
    this.markers = const [],
    this.compact = false,
    this.cacheOnly = false,
    this.tiles,
    this.cacheKey,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      if (size.isEmpty || !size.isFinite) return const SizedBox.shrink();
      final source = tiles ?? PreviewTiles.shared;
      if (compact && !cacheOnly) {
        final scale = math.min(
          MediaQuery.devicePixelRatioOf(context),
          384 / size.longestSide,
        );
        return _Thumbnail(
          (
            lines: lines,
            plan: plan,
            size: size,
            tiles: source,
            day: Theme.of(context).brightness == Brightness.light,
            palette: mapPalette(Theme.of(context).colorScheme),
            scale: scale,
          ),
          cacheKey: cacheKey,
          scroll: Scrollable.maybeOf(context)?.position.isScrollingNotifier,
          gallery: context.findAncestorStateOfType<_PreviewGalleryState>(),
          active: TickerMode.valuesOf(context).enabled,
        );
      }
      return _View(this, size, source);
    },
  );
}

class _View extends StatefulWidget {
  final RoutePreview preview;
  final Size size;
  final PreviewTiles tiles;
  const _View(this.preview, this.size, this.tiles);

  @override
  State<_View> createState() => _ViewState();
}

class _ViewState extends State<_View> {
  int _revision = 0;
  Map<PreviewTileKey, _Tile> _land = {};
  late PreviewFrame _frame;
  late int _samples;

  int get _count => widget.preview.lines.fold(0, (n, line) => n + line.length);

  void _project() {
    final preview = widget.preview;
    _samples = _count;
    _frame = PreviewFrame(
      preview.lines,
      widget.size,
      compact: preview.compact,
      plan: preview.plan,
      history: preview.history,
      markers: preview.markers,
    );
  }

  @override
  void initState() {
    super.initState();
    _project();
    _load();
  }

  @override
  void didUpdateWidget(_View oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.preview, next = widget.preview;
    final keys = _frame.keys;
    // Ignore unrelated thumbnail batches, clock ticks and list rebuilds. The
    // live recording is append-only, so keep its sample count separately.
    if (widget.size != oldWidget.size ||
        next.compact != old.compact ||
        _samples != _count ||
        !listEquals(old.lines, next.lines) ||
        !listEquals(old.markers, next.markers) ||
        !listEquals(old.history, next.history) ||
        !listEquals(old.plan, next.plan)) {
      _project();
    }
    if (widget.tiles != oldWidget.tiles ||
        old.cacheOnly != next.cacheOnly ||
        !listEquals(keys, _frame.keys)) {
      _load();
    }
  }

  void _load() {
    final revision = ++_revision;
    final keys = _frame.keys;
    final source = widget.tiles;
    _land = source._cached(keys);
    if (widget.preview.cacheOnly || _land.length == keys.length) return;

    // Avoid starting work for cards that only flash by during a fling.
    void request(Duration _) async {
      if (!mounted || revision != _revision) return;
      if (Scrollable.recommendDeferredLoadingForContext(context)) {
        WidgetsBinding.instance.addPostFrameCallback(request);
        return;
      }
      final result = await source._load(keys);
      if (mounted && revision == _revision && result.isNotEmpty) {
        setState(() => _land = result);
      }
    }

    WidgetsBinding.instance.addPostFrameCallback(request);
  }

  @override
  Widget build(BuildContext context) {
    final day = Theme.of(context).brightness == Brightness.light;
    return RepaintBoundary(
      child: CustomPaint(
        isComplex: true,
        size: widget.size,
        painter: _PreviewPainter(
          _frame,
          _land,
          day,
          mapPalette(Theme.of(context).colorScheme),
          dashed: widget.preview.dashed,
        ),
      ),
    );
  }
}

/// One projection for land, GPS fixes, leg breaks, distance scale and labels.
/// Keep x continuous across ±180°, wrapping only at the tile URL boundary.
@visibleForTesting
class PreviewFrame {
  final Size size;
  final bool compact;
  late final List<List<Offset>> trace, planned, historyLines;
  late final double metersPerPixel;
  late final Offset origin;
  final tiles = <(PreviewTileKey, Rect)>[];
  final numbered = <(int, Offset)>[];
  late final List<PreviewTileKey> keys = tiles
      .map((t) => t.$1)
      .toSet()
      .toList();

  PreviewFrame(
    PreviewLines lines,
    this.size, {
    this.compact = false,
    PreviewLines plan = const [],
    PreviewLines history = const [],
    List<List<double>> markers = const [],
  }) {
    Rect? bounds;
    List<List<Offset>> project(PreviewLines input) {
      final paths = <List<Offset>>[];
      for (final line in input) {
        var path = <Offset>[];
        void finish() {
          if (path.length >= 2) {
            for (final p in path) {
              final vertex = Rect.fromPoints(p, p);
              bounds = bounds?.expandToInclude(vertex) ?? vertex;
            }
            paths.add(path);
          }
          path = [];
        }

        for (final p in line) {
          if (p.length < 2 || !(p[0].abs() <= 180 && p[1].abs() <= 90)) {
            finish();
            continue;
          }
          final raw = world(p[0], p[1].clamp(-85.05112878, 85.05112878));
          final ref = path.lastOrNull?.dx ?? bounds?.center.dx ?? raw.dx;
          final fix = Offset(raw.dx + (ref - raw.dx).round(), raw.dy);
          if (path.lastOrNull != fix) path.add(fix);
        }
        finish();
      }
      return paths;
    }

    trace = project(lines);
    planned = project(plan);
    if (bounds == null) return;
    final box = bounds!;
    historyLines = project(history);
    final inset = compact
        ? const EdgeInsets.fromLTRB(10, 21, 12, 12)
        : const EdgeInsets.fromLTRB(26, 22, 52, 35);
    final inner = inset.deflateRect(Offset.zero & size);
    final scale = math.min(
      512.0 * (1 << 15),
      math.min(
        math.max(1.0, inner.width) / box.width,
        math.max(1.0, inner.height) / box.height,
      ),
    );
    final topLeft = box.center * scale - inner.center;
    origin = trace.isEmpty ? planned.first.first : trace.first.first;
    if (!compact) {
      for (final (index, p) in markers.indexed) {
        if (p.length < 2 || !(p[0].abs() <= 180 && p[1].abs() <= 90)) continue;
        final raw = world(p[0], p[1].clamp(-85.05112878, 85.05112878));
        final position =
            Offset(raw.dx + (box.center.dx - raw.dx).round(), raw.dy) * scale -
            topLeft;
        numbered.add((index + 1, position));
      }
    }
    final latitude =
        math.atan(math.exp((.5 - box.center.dy) * 2 * math.pi)) * 2 -
        math.pi / 2;
    metersPerPixel = math.cos(latitude) * 40075017 / scale;

    for (final line in [...trace, ...planned, ...historyLines]) {
      var used = 0;
      for (var i = 0; i < line.length; i++) {
        final xy = line[i] * scale - topLeft;
        if (used == 0 ||
            (xy - line[used - 1]).distanceSquared > .36 ||
            i == line.length - 1) {
          line[used++] = xy;
        }
      }
      line.length = used;
    }

    var z = (math.log(scale / (compact ? 110 : 185)) / math.ln2).floor().clamp(
      0,
      compact ? 11 : 13,
    );
    for (; ; z--) {
      final n = 1 << z, span = scale / n;
      final x0 = (topLeft.dx / span).floor(), y0 = (topLeft.dy / span).floor();
      final x1 = ((topLeft.dx + size.width) / span).ceil();
      final y1 = ((topLeft.dy + size.height) / span).ceil();
      if (z > 0 && (x1 - x0) * (y1 - y0) > 4) continue;
      for (var x = x0; x < x1; x++) {
        for (var y = math.max(0, y0); y < math.min(n, y1); y++) {
          final rect = Rect.fromLTWH(
            x * span - topLeft.dx,
            y * span - topLeft.dy,
            span,
            span,
          );
          tiles.add(((x: x % n, y: y, z: z), rect));
        }
      }
      break;
    }
  }
}
