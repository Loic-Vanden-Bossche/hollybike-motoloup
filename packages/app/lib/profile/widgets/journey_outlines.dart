import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';

import '../rider/rider_service.dart';

/// One private profile. Drop coordinates and pending requests as soon as their
/// rows leave the current result set, even if a later search includes them again.
class JourneyOutlines extends ChangeNotifier {
  JourneyOutlines(this._source);

  final RiderSource _source;
  final _cache = <int, JourneyOutline?>{};
  final _pending = <int, Object>{};
  bool _closed = false;

  JourneyOutline? operator [](int id) => _cache[id];

  void update(List<UserJourney> journeys) {
    if (_closed) return;
    final visible = {
      for (final j in journeys)
        if (j.id > 0) j.id,
    };
    _cache.removeWhere((id, _) => !visible.contains(id));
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
    var changed = false;
    try {
      final rows = await _source.outlines(ids);
      for (final id in ids) {
        if (_pending[id] != request) continue;
        final row = rows.where((r) => r['id'] == id).firstOrNull;
        final outline = JourneyOutline.parse(row?['lines']);
        _cache[id] = outline;
        if (outline != null) changed = true;
      }
    } catch (_) {
      // The list remains usable. A later refresh can retry unavailable files.
    } finally {
      for (final id in ids) {
        if (_pending[id] == request) _pending.remove(id);
      }
    }
    if (!_closed && changed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _pending.clear();
    _cache.clear();
    _source.close();
    super.dispose();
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
