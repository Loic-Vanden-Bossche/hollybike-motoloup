import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hollybike/journey/preview/preview_cache.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

import '../rider/rider_service.dart';

/// One private profile. Drop coordinates and pending requests as soon as their
/// rows leave the current result set, even if a later search includes them again.
class JourneyOutlines {
  JourneyOutlines(this._source, {this.scope, this.lazy = false});

  // The combined logbook can span many years. Only request a missing
  // thumbnail after SavedPreview failed to restore a mounted row.
  final bool lazy;
  final _queue = <int>{};

  void _enqueue(int id) {
    if (_queue.isEmpty) {
      scheduleMicrotask(() {
        if (_closed) return;
        final ids = _queue.toList();
        _queue.clear();
        for (var i = 0; i < ids.length; i += 16) {
          unawaited(_load(ids.sublist(i, math.min(i + 16, ids.length))));
        }
      });
    }
    _queue.add(id);
  }

  final String? scope;
  final _rides = <int, UserJourney>{};
  final _identities = <int, String>{};
  final _onDisk = <int>{};
  bool? _day;
  String? _palette;

  String? identity(int id) => _identities[id];

  // Signatures rotate independently of a recording. Never persist URLs,
  // query parameters, account identifiers or the GPS geometry.
  String _identity(UserJourney j) => PreviewCache.identity([
    'club',
    scope,
    j.id,
    j.createdAt.microsecondsSinceEpoch,
    Uri.tryParse(j.file)?.path ?? j.file.split('?').first,
    j.totalDistance,
    j.totalTime,
    j.totalElevationGain?.toString(),
    j.maxElevation?.toString(),
  ]);

  void forget(int id) {
    final key = identity(id);
    if (key != null) unawaited(PreviewCache.shared.forget(key));
  }

  final RiderSource _source;
  final _cache = <int, JourneyOutline?>{};
  final _rows = <int, ValueNotifier<JourneyOutline?>>{};
  final _pending = <int, Object>{};
  bool _closed = false;

  JourneyOutline? operator [](int id) => _cache[id];

  /// Newly loaded pages shouldn't invalidate every visible preview.
  ValueListenable<JourneyOutline?> watch(int id) {
    // A cached PNG could have been evicted or damaged since the batch check.
    // Watching is only necessary when the widget could not restore its bitmap.
    final row = _rows.putIfAbsent(id, () => ValueNotifier(_cache[id]));
    if (lazy && !_cache.containsKey(id) && !_pending.containsKey(id)) {
      _enqueue(id);
    }
    if (_onDisk.remove(id)) unawaited(_load([id]));
    return row;
  }

  void update(List<UserJourney> journeys, {bool day = true, String? palette}) {
    if (_closed) return;
    if (_day != day || _palette != palette) {
      _day = day;
      _palette = palette;
      _onDisk.clear();
    }
    final visible = <int>{};
    for (final j in journeys) {
      final id = j.id;
      if (id <= 0) continue;
      visible.add(id);
      if (scope == null || identical(j, _rides[id])) continue;
      _rides[id] = j;
      final key = _identity(j);
      if (key == _identities[id]) continue;
      _identities[id] = key;
      _cache.remove(id);
      _pending.remove(id);
      _onDisk.remove(id);
      _rows.remove(id)?.dispose();
    }
    _rides.removeWhere((id, _) => !visible.contains(id));
    _identities.removeWhere((id, _) => !visible.contains(id));
    _onDisk.removeWhere((id) => !visible.contains(id));
    _cache.removeWhere((id, _) => !visible.contains(id));
    _rows.removeWhere((id, row) {
      if (visible.contains(id)) return false;
      row.dispose();
      return true;
    });
    _pending.removeWhere((id, _) => !visible.contains(id));
    final missing = [
      for (final id in visible)
        if (!_cache.containsKey(id) &&
            !_pending.containsKey(id) &&
            !_onDisk.contains(id))
          id,
    ];
    const limit = 16; // /rider/outlines
    for (var i = 0; i < missing.length; i += limit) {
      unawaited(
        _load(
          missing.sublist(i, math.min(i + limit, missing.length)),
          day: day,
        ),
      );
    }
  }

  Future<void> _load(List<int> ids, {bool? day}) async {
    final request = Object();
    for (final id in ids) {
      _pending[id] = request;
    }
    try {
      var needed = ids;
      if (scope != null && day != null) {
        final hits = await Future.wait([
          for (final id in ids)
            PreviewCache.shared.contains(
              PreviewCache.key(_identities[id]!, day, _palette),
            ),
        ]);
        if (_closed) return;
        needed = [];
        for (final (i, id) in ids.indexed) {
          if (_pending[id] != request) continue;
          if (hits[i] && !_rows.containsKey(id)) {
            _onDisk.add(id);
          } else {
            needed.add(id);
          }
        }
        if (needed.isEmpty) return;
      }
      final rows = await _source.outlines(needed);
      if (_closed || !needed.any((id) => _pending[id] == request)) return;
      final data = <int, Object?>{};
      var samples = 0;
      for (final row in rows) {
        final id = row['id'];
        final raw = row['lines'];
        if (id is! int || _pending[id] != request || raw is! List) continue;
        data[id] = raw;
        for (final leg in raw.whereType<List>()) {
          samples += leg.length;
        }
      }
      // A full page can contain thousands of coordinate pairs. Transfer
      // the result once, keeping small updates synchronous and cheap.
      final parsed = samples > 1000 ? await _parsePage(data) : _parse(data);
      for (final id in needed) {
        if (_pending[id] != request) continue;
        _cache[id] = parsed[id];
        _rows[id]?.value = parsed[id];
      }
    } catch (_) {
      // The list remains usable. A later refresh can retry unavailable files.
    } finally {
      for (final id in ids) {
        if (_pending[id] == request) _pending.remove(id);
      }
    }
  }

  static Map<int, JourneyOutline?> _parse(Map<int, Object?> data) =>
      data.map((id, value) => MapEntry(id, JourneyOutline.parse(value)));

  static Future<Map<int, JourneyOutline?>> _parsePage(Map<int, Object?> data) =>
      Isolate.run(() => _parse(data));

  void dispose() {
    _closed = true;
    _pending.clear();
    _cache.clear();
    _rides.clear();
    _identities.clear();
    _onDisk.clear();
    _source.close();
    for (final row in _rows.values) {
      row.dispose();
    }
    _rows.clear();
  }
}

/// Keep the geographic coordinates until the preview knows its size. The
/// projection is shared with solo rides, including gaps and the date line.
@immutable
class JourneyOutline {
  const JourneyOutline._(this.lines);
  final List<List<List<double>>> lines;

  static JourneyOutline? parse(Object? raw) {
    if (raw is! List) return null;
    final legs = <List<List<double>>>[];
    var path = <List<double>>[];
    void finish() {
      if (path.length > 1) legs.add(List.unmodifiable(path));
      path = [];
    }

    for (final line in raw.whereType<List>()) {
      for (final point in line) {
        if (point case [num lon, num lat, ...]
            when lon.abs() <= 180 && lat.abs() <= 90) {
          if (path.isEmpty || path.last[0] != lon || path.last[1] != lat) {
            path.add(
              List<double>.unmodifiable([lon.toDouble(), lat.toDouble()]),
            );
          }
        } else {
          finish();
        }
      }
      finish();
    }
    return legs.isEmpty ? null : JourneyOutline._(List.unmodifiable(legs));
  }
}
