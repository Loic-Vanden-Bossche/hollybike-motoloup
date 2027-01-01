part of 'route_preview.dart';

/// Compact previews use immutable paths. Identity distinguishes two recordings
/// with the same id, even when switching profiles or replacing a recording.
typedef _Snapshot = ({
  PreviewLines lines,
  PreviewLines plan,
  Size size,
  PreviewTiles tiles,
  bool day,
  MapPalette? palette,
  double scale,
});

/// Transient previews (drafts and routes with no stable identity) stay in
/// this list. Only completed, account-scoped thumbnails can use PreviewCache.
class PreviewGallery extends StatefulWidget {
  final Widget child;
  final Object? revision;

  const PreviewGallery({super.key, required this.child, this.revision});

  @override
  State<PreviewGallery> createState() => _PreviewGalleryState();
}

class _PreviewGalleryState extends State<PreviewGallery> {
  final _images = PreviewMemory<_Snapshot>();

  @override
  void didUpdateWidget(PreviewGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) _images.clear();
  }

  @override
  void dispose() {
    _images.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Look up the finished image before subscribing to a GPS outline or opening a
/// private journal. A synchronous hit skips both the placeholder and animation.
class SavedPreview extends StatelessWidget {
  const SavedPreview({
    super.key,
    required this.identity,
    required this.placeholder,
    required this.builder,
  });

  final String identity;
  final Widget placeholder;
  final Widget Function(String cacheKey) builder;

  @override
  Widget build(BuildContext context) {
    final day = Theme.of(context).brightness == Brightness.light;
    final palette = mapPalette(Theme.of(context).colorScheme);
    final key = PreviewCache.key(identity, day, palette?.previewKey);
    return _Lookup(key, this, key: ValueKey(key));
  }
}

class _Lookup extends StatefulWidget {
  const _Lookup(this.cacheKey, this.preview, {super.key});
  final String cacheKey;
  final SavedPreview preview;

  @override
  State<_Lookup> createState() => _LookupState();
}

class _LookupState extends State<_Lookup> {
  static int _reads = 0;
  static final _waiting = <_LookupState>{};
  ui.Image? _image;
  bool _miss = false;
  bool _pending = false;
  bool _active = false;
  bool _reveal = false;

  @override
  void initState() {
    super.initState();
    _image = PreviewCache.shared.peek(widget.cacheKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _active = TickerMode.valuesOf(context).enabled;
    if (!_active || MediaQuery.disableAnimationsOf(context)) _reveal = false;
    if (_active && !_miss && _image == null && !_pending) {
      _pending = true;
      _tryRestore();
    }
  }

  // Let ordinary scrolling reveal the PNG ahead of the visible edge. Skip
  // rows flown past at speed and cap the number of concurrent decoders.
  void _tryRestore() {
    if (!mounted || !_active) {
      _pending = false;
      return;
    }
    if (Scrollable.recommendDeferredLoadingForContext(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryRestore());
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    if (_reads >= 3) {
      _waiting.add(this);
    } else {
      unawaited(_restore());
    }
  }

  Future<void> _restore() async {
    _reads++;
    final ui.Image? image;
    try {
      image = await PreviewCache.shared.restore(
        widget.cacheKey,
        wanted: () => mounted && _active,
      );
    } finally {
      _reads--;
      _pending = false;
      while (_reads < 3 && _waiting.isNotEmpty) {
        final next = _waiting.first;
        _waiting.remove(next);
        next._tryRestore();
      }
    }
    if (!mounted || !_active) {
      image?.dispose();
      return;
    }
    setState(() {
      _image = image;
      _miss = image == null;
      _reveal = image != null && !MediaQuery.disableAnimationsOf(context);
    });
  }

  @override
  void dispose() {
    _waiting.remove(this);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    if (_miss) return preview.builder(widget.cacheKey);
    final image = _image;
    if (image == null) return preview.placeholder;
    final bitmap = _bitmap(image);
    if (!_reveal) return bitmap;
    return _revealMap(
      preview.placeholder,
      bitmap,
      () => setState(() => _reveal = false),
    );
  }
}

Widget _bitmap(ui.Image image) =>
    RawImage(image: image, fit: BoxFit.fill, filterQuality: FilterQuality.low);

// Keep the sketch fully opaque underneath so the line and pins never blink.
// Both layers are static throughout the transition. Drop the sketch at the end.
Widget _revealMap(Widget before, Widget after, VoidCallback done) {
  return Stack(
    fit: StackFit.expand,
    children: [
      before,
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        onEnd: done,
        builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
        child: after,
      ),
    ],
  );
}

class _Thumbnail extends StatefulWidget {
  const _Thumbnail(
    this.snapshot, {
    required this.gallery,
    required this.cacheKey,
    required this.scroll,
    required this.active,
  });

  final _Snapshot snapshot;
  final _PreviewGalleryState? gallery;
  final String? cacheKey;
  final ValueNotifier<bool>? scroll;
  final bool active;

  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  ui.Image? _image;
  PreviewFrame? _frame;
  Map<PreviewTileKey, _Tile>? _land;
  bool _requested = false;
  int _revision = 0;

  bool get _idle => widget.active && widget.scroll?.value != true;

  @override
  void initState() {
    super.initState();
    widget.scroll?.addListener(_resume);
    _reset();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_image != null && MediaQuery.disableAnimationsOf(context)) {
      _frame = null;
    }
  }

  @override
  void didUpdateWidget(_Thumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scroll != widget.scroll) {
      oldWidget.scroll?.removeListener(_resume);
      widget.scroll?.addListener(_resume);
    }
    if (oldWidget.cacheKey != widget.cacheKey ||
        oldWidget.snapshot != widget.snapshot ||
        oldWidget.gallery != widget.gallery) {
      _reset();
    } else {
      if (_image != null && !_idle) _frame = null;
      _resume();
    }
  }

  void _reset() {
    _revision++;
    _image?.dispose();
    final cacheKey = widget.cacheKey;
    _image = cacheKey == null
        ? widget.gallery?._images.read(widget.snapshot)
        : PreviewCache.shared.peek(cacheKey);
    _frame = null;
    _land = null;
    _requested = false;
    _resume();
  }

  // Never run the vector painter inside a scrolling list. Until a bitmap is
  // ready the lightweight GPS line remains visible (also when offline).
  void _resume() {
    if (!_idle || _image != null) return;
    if (_land != null) {
      _enqueue();
    } else if (!_requested) {
      _requested = true;
      final revision = _revision;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || revision != _revision) return;
        if (!_idle) {
          _requested = false;
          return;
        }
        final frame = _frame!;
        if (frame.keys.isEmpty) return;
        final land = await widget.snapshot.tiles._load(
          frame.keys,
          wanted: () => mounted && revision == _revision,
        );
        if (!mounted || revision != _revision || land.isEmpty) return;
        _land = land;
        if (_idle) _enqueue();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  // A batch can resolve many cards at once. Admit at most one rasterization
  // per frame and yield while building the native paths of a dense city.
  static final _pending = <_ThumbnailState>{};
  static bool _running = false;

  void _enqueue() {
    _pending.add(this);
    if (!_running) unawaited(_drain());
  }

  static Future<void> _drain() async {
    _running = true;
    try {
      while (_pending.isNotEmpty) {
        await WidgetsBinding.instance.endOfFrame;
        if (_pending.isEmpty) break;
        final row = _pending.first;
        _pending.remove(row);
        if (!row.mounted || !row._idle || row._land == null) continue;
        await row._render();
      }
    } finally {
      _running = false;
    }
  }

  Future<void> _render() async {
    final frame = _frame!, land = _land!;
    final timer = Stopwatch()..start();
    for (final tile in land.values) {
      while (tile.prepareBatch()) {
        if (timer.elapsedMicroseconds >= 1400) {
          _enqueue();
          return;
        }
      }
    }
    final key = widget.snapshot;
    final revision = _revision;
    final size = key.size;
    final width = math.min(384, (size.width * key.scale).ceil());
    final height = math.min(384, (size.height * key.scale).ceil());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(width / size.width, height / size.height);
    _PreviewPainter(frame, land, key.day, key.palette).paint(canvas, size);
    final picture = recorder.endRecording();
    _land = null;
    try {
      final ui.Image image;
      try {
        image = await picture.toImage(width, height);
      } on Exception {
        // Keep the GPS sketch if the graphics context is unavailable.
        return;
      }
      if (!mounted || _revision != revision) {
        image.dispose();
        return;
      }
      // A partial map is still useful now. Retry missing tiles on re-entry.
      if (land.length == frame.keys.length) {
        final cacheKey = widget.cacheKey;
        if (cacheKey == null) {
          widget.gallery?._images.save(key, image);
        } else {
          unawaited(PreviewCache.shared.save(cacheKey, image));
        }
      }
      setState(() {
        _image = image;
        if (!_idle || MediaQuery.disableAnimationsOf(context)) _frame = null;
      });
    } finally {
      picture.dispose();
    }
  }

  @override
  void dispose() {
    _pending.remove(this);
    widget.scroll?.removeListener(_resume);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = widget.snapshot;
    final image = _image;
    if (image != null && _frame == null) return _bitmap(image);
    _frame ??= PreviewFrame(key.lines, key.size, compact: true, plan: key.plan);
    final sketch = RepaintBoundary(
      child: CustomPaint(
        size: key.size,
        painter: _PreviewPainter(_frame!, const {}, key.day, key.palette),
      ),
    );
    if (image == null) return sketch;
    return _revealMap(
      sketch,
      _bitmap(image),
      () => setState(() => _frame = null),
    );
  }
}
