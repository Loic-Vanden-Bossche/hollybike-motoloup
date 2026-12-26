import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

import '../rider/rider_service.dart';

/// One private profile. Drop coordinates and pending requests as soon as their
/// rows leave the current result set, even if a later search includes them again.
class JourneyOutlines {
  JourneyOutlines(this._source);

  final RiderSource _source;
  final _cache = <int, JourneyOutline?>{};
  final _rows = <int, ValueNotifier<JourneyOutline?>>{};
  final _pending = <int, Object>{};
  bool _closed = false;

  JourneyOutline? operator [](int id) => _cache[id];

  /// Newly loaded pages shouldn't invalidate every visible preview.
  ValueListenable<JourneyOutline?> watch(int id) =>
      _rows.putIfAbsent(id, () => ValueNotifier(_cache[id]));

  void update(List<UserJourney> journeys) {
    if (_closed) return;
    final visible = {
      for (final j in journeys)
        if (j.id > 0) j.id,
    };
    _cache.removeWhere((id, _) => !visible.contains(id));
    _rows.removeWhere((id, row) {
      if (visible.contains(id)) return false;
      row.dispose();
      return true;
    });
    _pending.removeWhere((id, _) => !visible.contains(id));
    final missing = [
      for (final id in visible)
        if (!_cache.containsKey(id) && !_pending.containsKey(id)) id,
    ];
    const limit = 16; // /rider/outlines
    for (var i = 0; i < missing.length; i += limit) {
      unawaited(_load(missing.sublist(i, math.min(i + limit, missing.length))));
    }
  }

  Future<void> _load(List<int> ids) async {
    final request = Object();
    for (final id in ids) {
      _pending[id] = request;
    }
    try {
      final rows = await _source.outlines(ids);
      if (_closed || !ids.any((id) => _pending[id] == request)) return;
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
      for (final id in ids) {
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
