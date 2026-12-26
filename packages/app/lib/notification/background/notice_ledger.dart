import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// Small per-installation delivery journal. No route, title, email, location,
/// or metrics are copied here. Receipts are opaque and require authentication.
class NoticeLedger {
  static const _retention = Duration(days: 7);
  final String binding;
  final int _now;
  final Map<String, int> _seen = {};
  final Map<String, SummarySlot> summaries = {};
  final Map<int, String> pending = {};
  int _readThrough = 0;

  NoticeLedger(this.binding, DateTime now, [String? source])
    : _now = now.millisecondsSinceEpoch {
    if (source == null) return;
    try {
      final json = jsonDecode(source);
      if (json['binding'] != binding) return;
      _readThrough = json['readThrough'] ?? 0;
      final cutoff = _now - _retention.inMilliseconds;
      for (final entry in (json['seen'] as Map).entries) {
        if (entry.value >= cutoff) _seen[entry.key] = entry.value;
      }
      for (final item in json['summaries']) {
        final slot = SummarySlot.read(item);
        if (slot.time >= cutoff) summaries[slot.key] = slot;
      }
      for (final item in json['pending']) {
        final time = _seen['p${item[0]}'];
        if (time != null &&
            time >= _now - const Duration(days: 1).inMilliseconds) {
          pending[item[0]] = item[1];
        }
      }
    } on FormatException {
      // A damaged cache cannot invalidate a saved ride or a server inbox.
    } on TypeError {
      _seen.clear();
      summaries.clear();
      pending.clear();
    }
  }

  String encode() => jsonEncode({
    'binding': binding,
    'readThrough': _readThrough,
    'seen': _seen,
    'summaries': summaries.values.map((s) => s.toJson()).toList(),
    'pending': [
      for (final e in pending.entries) [e.key, e.value],
    ],
  });

  bool delivered(int id) => id <= _readThrough || _seen.containsKey('n$id');

  void clear() {
    _seen.clear();
    summaries.clear();
    pending.clear();
    _readThrough = 0;
  }

  Set<String> read({int? only, int? through}) {
    if (only != null) remember(only);
    if (through != null && through > _readThrough) {
      _readThrough = through;
      pending.removeWhere((id, _) => id <= through);
    }
    return {
      for (final s in summaries.values)
        if (s.notice != null && (s.notice == only || s.notice! <= _readThrough))
          s.tag,
    };
  }

  void remember(int id) {
    pending.remove(id);
    _remember('n$id');
  }

  void defer(int id, String receipt) {
    if (delivered(id) || pending.containsKey(id)) return;
    pending[id] = receipt;
    _remember('p$id');
    if (pending.length > 32) pending.remove(pending.keys.first);
  }

  void _remember(String key) {
    _seen[key] = _now;
    if (_seen.length > 512) _seen.remove(_seen.keys.first);
  }

  /// Android identifies a card by (tag,id), but the plugin uses just the
  /// number as the request code. Keep summaries separate from positive pushes.
  SummarySlot slot({int? event, int? solo, int? owner}) {
    final key = sha256
        .convert(utf8.encode(jsonEncode([binding, event, solo, owner])))
        .toString();
    final known = summaries[key];
    if (known != null) return known;
    var id = -1 - int.parse(key.substring(0, 7), radix: 16);
    while (summaries.values.any((s) => s.id == id)) {
      id = id == -0x10000000 ? -1 : id - 1;
    }
    if (summaries.length >= 128) summaries.remove(summaries.keys.first);
    return summaries[key] = SummarySlot(key, id, _now, event, solo, owner);
  }

  /// Firebase and the UI have separate isolates. File.create(exclusive: true)
  /// arbitrates both engines. Never hold this lock across a network request.
  static Future<T> access<T>(
    String binding,
    Future<T> Function(NoticeLedger ledger) action, {
    Directory? directory,
  }) async {
    final dir = directory ?? await getApplicationSupportDirectory();
    final file = File('${dir.path}/notice-ledger-v1');
    final lock = File('${file.path}.lock');
    for (var attempt = 0; ; attempt++) {
      try {
        await lock.create(exclusive: true);
        break;
      } on PathExistsException {
        if (attempt >= 80) rethrow;
        // A killed process may leave a marker in private app storage.
        final stat = await lock.stat();
        if (stat.type == FileSystemEntityType.file &&
            DateTime.now().difference(stat.modified) >
                const Duration(seconds: 15)) {
          try {
            await lock.delete();
          } on PathNotFoundException {
            // Another engine already recovered it.
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    }
    try {
      final source = await file.exists() ? await file.readAsString() : null;
      final ledger = NoticeLedger(binding, DateTime.now(), source);
      final before = ledger.encode();
      final result = await action(ledger);
      final next = ledger.encode();
      if (next != before) {
        final temp = File('${file.path}.next');
        await temp.writeAsString(next, flush: true);
        await temp.rename(file.path);
      }
      return result;
    } finally {
      await lock.delete();
    }
  }
}

class SummarySlot {
  final String key;
  final int id, time;
  final int? event, solo, owner;
  bool saved = false;
  bool discreet = false;
  int? notice;
  String? receipt;

  String get tag => 'ride_summary_$key';
  bool get published => saved || notice != null;

  SummarySlot(this.key, this.id, this.time, this.event, this.solo, this.owner);

  SummarySlot.read(Map<String, dynamic> data)
    : key = data['key'],
      id = data['id'],
      time = data['time'],
      event = data['event'],
      solo = data['solo'],
      owner = data['owner'],
      saved = data['saved'],
      discreet = data['discreet'],
      notice = data['notice'],
      receipt = data['receipt'];

  Map<String, Object?> toJson() => {
    'key': key,
    'id': id,
    'time': time,
    'event': ?event,
    'solo': ?solo,
    'owner': ?owner,
    'saved': saved,
    'discreet': discreet,
    'notice': ?notice,
    'receipt': ?receipt,
  };
}
