part of 'route_preview.dart';

/// Session-independent public tiles only. No account headers, track coordinates
/// or signed file links enter requests or this in-memory cache.
class PreviewTiles {
  static PreviewTiles shared = PreviewTiles();
  final Fetch _fetch;

  PreviewTiles({Fetch? fetch}) : _fetch = fetch ?? PublicFiles().read;

  final _lru = <PreviewTileKey, _Tile>{};
  final _jobs = <PreviewTileKey, Completer<_Tile?>>{};
  final _queue = Queue<PreviewTileKey>();
  int _workers = 0, _vertices = 0;
  Future<String>? _source;
  DateTime? _expires;

  @visibleForTesting
  Future<void> warm(
    PreviewLines lines,
    Size size, {
    bool compact = false,
    PreviewLines plan = const [],
  }) async {
    await _load(PreviewFrame(lines, size, compact: compact, plan: plan).keys);
  }

  Map<PreviewTileKey, _Tile> _cached(List<PreviewTileKey> keys) => {
    for (final k in keys)
      if (_lru.remove(k) case final tile?) k: _lru[k] = tile,
  };

  Future<Map<PreviewTileKey, _Tile>> _load(List<PreviewTileKey> keys) async {
    final results = _cached(keys);
    await Future.wait(
      keys.where((k) => !results.containsKey(k)).map((k) async {
        final tile = await _request(k);
        if (tile != null) results[k] = tile;
      }),
    );
    return results;
  }

  Future<_Tile?> _request(PreviewTileKey k) {
    final job = _jobs[k];
    if (job != null) return job.future;
    // Keep only the most recent screenful of requests during fast scrolling.
    if (_queue.length >= 16) _jobs.remove(_queue.removeFirst())!.complete(null);
    final next = _jobs[k] = Completer<_Tile?>();
    _queue.addLast(k);
    if (_workers < 2) unawaited(_work());
    return next.future;
  }

  Future<String> _template() async {
    final bytes = await _fetch(Uri.https(tileHost, '/planet'), 300000);
    final url = jsonDecode(utf8.decode(bytes))['tiles'][0] as String;
    if (!RegExp(
      r'^https://tiles\.openfreemap\.org/planet/[\w.-]+/\{z\}/\{x\}/\{y\}\.pbf$',
    ).hasMatch(url)) {
      throw const FormatException('Source cartographique inattendue');
    }
    return url;
  }

  Future<void> _work() async {
    _workers++;
    while (_queue.isNotEmpty) {
      final k = _queue.removeFirst();
      _Tile? result;
      var hasSource = false;
      try {
        final now = DateTime.now();
        if (_expires == null || !now.isBefore(_expires!)) {
          _expires = now.add(const Duration(hours: 6));
          _source = _template();
        }
        final template = await _source!;
        hasSource = true;
        final path = template.replaceFirst(
          '{z}/{x}/{y}',
          '${k.z}/${k.x}/${k.y}',
        );
        final data = await _fetch(Uri.parse(path), 1500000);
        final tile = await compute(_decodeTile, data);
        result = tile;
        _lru[k] = tile;
        _vertices += tile.vertices;
        while (_lru.length > 24 || _vertices > 220000) {
          _vertices -= _lru.remove(_lru.keys.first)!.vertices;
        }
      } catch (_) {
        // A missing tile should never remove its neighbours. Only a failed
        // source definition invalidates the entire pending batch.
        if (!hasSource) {
          _expires = DateTime.now();
          while (_queue.isNotEmpty) {
            _jobs.remove(_queue.removeFirst())!.complete(null);
          }
        }
      }
      _jobs.remove(k)!.complete(result);
    }
    _workers--;
  }
}

enum _Layer { wood, town, river, water, street, secondary, arterial }

typedef _Label = ({Offset point, int rank, String name});

class _Tile {
  final Map<_Layer, Float32List> geometry;
  final List<_Label> labels;
  final int vertices;
  _Tile(this.geometry, this.labels, this.vertices);

  // Only materialise native paths on the UI isolate, once per public tile.
  late final paths = geometry.map((layer, data) {
    final path = Path();
    var move = true;
    for (var i = 0; i < data.length; i += 2) {
      if (data[i].isNaN) {
        move = true;
      } else if (move) {
        path.moveTo(data[i], data[i + 1]);
        move = false;
      } else {
        path.lineTo(data[i], data[i + 1]);
      }
    }
    return MapEntry(layer, path);
  });
}

/// Decode, select and simplify off the main isolate. Store coordinates in a
/// common 4096-unit grid, sharing the same outlines across sizes and themes.
_Tile _decodeTile(Uint8List data) {
  final tile = VectorTile.fromBytes(bytes: data);
  final shapes = <_Layer, List<double>>{};
  final labels = <_Label>[];
  int vertices = 0;
  for (final layer in tile.layers) {
    if (!const {
          'water',
          'waterway',
          'landcover',
          'landuse',
          'transportation',
          'place',
          'mountain_peak',
        }.contains(layer.name) ||
        layer.extent <= 0) {
      continue;
    }
    final scale = 4096 / layer.extent;
    for (final f in layer.features) {
      final props = f.decodeProperties();
      final kind = props['class']?.stringValue;
      if (f.type == VectorTileGeomType.POINT) {
        final rank = switch (kind) {
          'city' => 0,
          'town' => 1,
          'village' => 2,
          'suburb' || 'borough' || 'saddle' => 3,
          'hamlet' || 'neighbourhood' => 4,
          _ => null,
        };
        final name =
            (props['name:fr']?.stringValue ?? props['name']?.stringValue)
                ?.trim();
        if (rank == null || name == null || name.isEmpty || name.length > 72) {
          continue;
        }
        final point = f.decodePoint().firstOrNull;
        if (point == null || point.length != 2) continue;
        labels.add((
          point: Offset(point[0] * scale, point[1] * scale),
          rank: rank,
          name: name,
        ));
        continue;
      }

      final type = switch ((layer.name, kind)) {
        ('landcover', 'wood' || 'forest') => _Layer.wood,
        ('landuse', 'residential' || 'commercial' || 'industrial') =>
          _Layer.town,
        ('water', _) => _Layer.water,
        ('waterway', 'river' || 'canal') => _Layer.river,
        ('transportation', 'primary' || 'motorway' || 'trunk') =>
          _Layer.arterial,
        ('transportation', 'secondary' || 'tertiary') => _Layer.secondary,
        ('transportation', 'minor' || 'residential') => _Layer.street,
        _ => null,
      };
      if (type == null || props['brunnel']?.stringValue == 'tunnel') continue;
      final rings = f.type == VectorTileGeomType.POLYGON
          ? f.decodePolygon().expand((polygon) => polygon)
          : f.decodeLineString();
      final dest = shapes.putIfAbsent(type, () => []);
      for (final ring in rings) {
        if (ring.length < 2) continue;
        double x = double.infinity, y = double.infinity;
        for (final pt in ring) {
          final dx = pt[0] * scale, dy = pt[1] * scale;
          if (!identical(pt, ring.last) &&
              (x - dx).abs() + (y - dy).abs() < 7) {
            continue;
          }
          dest
            ..add(x = dx)
            ..add(y = dy);
          if (++vertices > 65000) throw const FormatException();
        }
        dest
          ..add(double.nan)
          ..add(0);
      }
    }
  }
  labels.sort((a, b) => a.rank.compareTo(b.rank));
  return _Tile(
    shapes.map((k, v) => MapEntry(k, Float32List.fromList(v))),
    labels.take(256).toList(),
    vertices,
  );
}
