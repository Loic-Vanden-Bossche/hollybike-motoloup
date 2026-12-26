part of 'route_preview.dart';

/// Compact previews use immutable paths. Identity distinguishes two recordings
/// with the same id, even when switching profiles or replacing a recording.
typedef _Snapshot = ({
  PreviewLines lines,
  PreviewLines plan,
  Size size,
  PreviewTiles tiles,
  bool day,
  double scale,
});

/// Keep private route images local to the list. Only public map tiles are
/// shared between screens. A row holds its own image handle during eviction.
class PreviewGallery extends StatefulWidget {
  final Widget child;
  final Object? revision;

  const PreviewGallery({super.key, required this.child, this.revision});

  @override
  State<PreviewGallery> createState() => _PreviewGalleryState();
}

class _PreviewGalleryState extends State<PreviewGallery>
    with WidgetsBindingObserver {
  final _images = <_Snapshot, ui.Image>{};
  int _pixels = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  ui.Image? _read(_Snapshot key) {
    final hit = _images.remove(key);
    if (hit == null) return null;
    _images[key] = hit;
    return hit.clone();
  }

  void _save(_Snapshot key, ui.Image image) {
    if (_images.containsKey(key)) return;
    _images[key] = image.clone();
    _pixels += image.width * image.height;
    // At most 8 MiB of RGBA pixels, even on high-density phones.
    while (_images.length > 32 || _pixels > 2 * 1024 * 1024) {
      final evicted = _images.remove(_images.keys.first)!;
      _pixels -= evicted.width * evicted.height;
      evicted.dispose();
    }
  }

  @override
  void didUpdateWidget(PreviewGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) _clear();
  }

  @override
  void didHaveMemoryPressure() => _clear();

  void _clear() {
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    _pixels = 0;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Thumbnail extends StatefulWidget {
  const _Thumbnail(
    this.snapshot, {
    required this.gallery,
    required this.scroll,
    required this.active,
  });

  final _Snapshot snapshot;
  final _PreviewGalleryState? gallery;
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
  void didUpdateWidget(_Thumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scroll != widget.scroll) {
      oldWidget.scroll?.removeListener(_resume);
      widget.scroll?.addListener(_resume);
    }
    if (oldWidget.snapshot != widget.snapshot ||
        oldWidget.gallery != widget.gallery) {
      _reset();
    } else {
      _resume();
    }
  }

  void _reset() {
    _revision++;
    _image?.dispose();
    _image = widget.gallery?._read(widget.snapshot);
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
    final width = (size.width * key.scale).ceil();
    final height = (size.height * key.scale).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(width / size.width, height / size.height);
    _PreviewPainter(frame, land, key.day).paint(canvas, size);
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
      if (land.length == frame.keys.length) widget.gallery?._save(key, image);
      setState(() {
        _image = image;
        _frame = null;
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
    if (image != null) {
      return RawImage(
        image: image,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.low,
      );
    }
    _frame ??= PreviewFrame(key.lines, key.size, compact: true, plan: key.plan);
    return RepaintBoundary(
      child: CustomPaint(
        size: key.size,
        painter: _PreviewPainter(_frame!, const {}, key.day),
      ),
    );
  }
}
