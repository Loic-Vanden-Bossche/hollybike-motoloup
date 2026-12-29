import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:hollybike/shared/types/json_map.dart';

import 'library.dart';

List<JsonMap> travelRows(Object? raw) =>
    (raw as List? ?? const []).cast<JsonMap>();

/// Private to one OfflineLibrary session, under offline-v1 (excluded from Android backup).
/// Store an immutable attachment before switching its manifest pointer. A failed
/// transfer cannot truncate the last usable version.
class TravelFolder {
  final OfflineLibrary library;
  final int event;
  TravelFolder(this.library, this.event);
  String get endpoint => '/events/$event/voyage/documents';
  Directory get dir => Directory('${library.root.path}/dossier-$event');
  File get index => File('${dir.path}/index.json');
  JsonMap manifest = {};
  bool online = false;
  bool denied = false;
  List<JsonMap> get days => travelRows(manifest['days']);
  List<JsonMap> get items => travelRows(manifest['items']);
  List<JsonMap> get copies => travelRows(manifest['copies']);
  List<JsonMap> get programs => travelRows(manifest['programs']);
  JsonMap? copy(int id) => copies.where((t) => t['id'] == id).firstOrNull;
  bool stale(JsonMap item) => copy(item['id'])?['updated'] != item['updated'];
  void _active() {
    if (!library.ready || library.closed || library.session == null) {
      throw StateError('Compte modifié');
    }
  }

  static Future<List<int>> saved(OfflineLibrary lib) async {
    if (!lib.ready || lib.closed || lib.session == null) return [];
    final found = <int>[];
    await for (final entity in lib.root.list(followLinks: false)) {
      if (lib.closed) return [];
      final m = RegExp(r'/dossier-(\d+)$').firstMatch(entity.path);
      if (entity is Directory &&
          m != null &&
          await File('${entity.path}/index.json').exists()) {
        found.add(int.parse(m[1]!));
      }
    }
    return found..sort();
  }

  Future<void> read() async {
    _active();
    if (await index.exists()) {
      final result = jsonDecode(await index.readAsString()) as JsonMap;
      _active();
      manifest = result;
    }
  }

  File _file(JsonMap row) =>
      File('${dir.path}/${row['id'] as int}-${row['updated'] as int}.bin');

  Future<void> _commit(JsonMap next) async {
    _active();
    // Never store the server's base64 attachment in the manifest.
    next.remove('content');
    final old = copies;
    await dir.create(recursive: true);
    final tmp = File(
      '${index.path}-${DateTime.now().microsecondsSinceEpoch}.part',
    );
    await tmp.writeAsString(jsonEncode(next), flush: true);
    _active();
    await tmp.rename(index.path);
    manifest = next;
    for (final entry in old) {
      if (copy(entry['id'])?['updated'] != entry['updated']) {
        await _discard(_file(entry));
      }
    }
  }

  Future<void> _discard(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // The unreferenced file can no longer be opened via the folder.
    }
  }

  Future<void> clear() async {
    _active();
    manifest = {};
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<JsonMap> _request([JsonMap? change]) async {
    _active();
    try {
      final response = await library.api(endpoint, change);
      _active();
      final ids = travelRows(response['items']).map((e) => e['id']).toSet();
      final active = travelRows(response['days']).map((e) => e['id']).toSet();
      await _commit({
        ...response,
        'copies': copies.where((t) => ids.contains(t['id'])).toList(),
        'programs': programs.where((p) => active.contains(p['day'])).toList(),
      });
      online = true;
      denied = false;
      return response;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (const {401, 403, 404, 410}.contains(code)) {
        if (change != null && code == 403) {
          // A single item may have been withdrawn. Recheck the whole manifest.
          await _request();
        } else {
          denied = true;
          await clear();
        }
      }
      rethrow;
    }
  }

  Future<void> refresh() async {
    online = false;
    await _request();
  }

  Future<void> edit(JsonMap change) async {
    await _request(change);
  }

  Future<Uint8List> open(int id) async {
    _active();
    final saved = copy(id);
    if (saved == null || denied) throw StateError('Accès retiré');
    final data = await _file(saved).readAsBytes();
    if (sha256.convert(data).toString() != saved['digest']) {
      throw const FormatException();
    }
    _active();
    return data;
  }

  Future<void> download(JsonMap ticket) async {
    final packet = await _request({
      'action': 'fetch',
      'id': ticket['id'],
      'updated': ticket['updated'],
    });
    final data = base64Decode(packet['content']);
    if (data.length != ticket['size'] ||
        data.length > 3145728 ||
        !items.any(
          (i) => i['id'] == ticket['id'] && i['updated'] == ticket['updated'],
        )) {
      throw const FormatException();
    }
    final path = _file(ticket);
    final temp = File('${path.path}.part');
    try {
      await temp.writeAsBytes(data, flush: true);
      _active();
      await temp.rename(path.path);
      await _commit({
        ...manifest,
        'copies': [
          for (final saved in copies)
            if (saved['id'] != ticket['id']) saved,
          {...ticket, 'digest': sha256.convert(data).toString()},
        ],
      });
    } finally {
      await _discard(temp);
    }
  }

  /// Keep only the timetable, the member's own response and fallback points.
  /// Names and choices of other participants never enter the offline folder.
  Future<void> prepare(int day) async {
    await refresh();
    final info = days.firstWhere((d) => d['id'] == day);
    final view = await library.api('/events/$event/voyage');
    _active();
    if (view['revision'] != manifest['revision']) {
      throw StateError('Programme modifié');
    }
    final program = {
      'day': day,
      'revision': view['revision'],
      'saved': DateTime.now().millisecondsSinceEpoch,
      'services': [
        for (final s in travelRows(view['services']))
          if (s['day'] == day)
            {
              for (final k in [
                'name',
                'start',
                'offset',
                'destination',
                'mine',
                'kind',
              ])
                k: s[k],
            },
      ],
      'supplies': [
        for (final s in travelRows(view['supplies']))
          if (s['day'] == day && s['backup'] == true) s,
      ],
      'stages': [
        for (final s in travelRows(view['stages']))
          if (s['day'] == day) s['line'],
      ],
    };
    await _commit({
      ...manifest,
      'programs': [
        for (final p in programs)
          if (p['day'] != day) p,
        program,
      ],
    });
    for (final item in items.where((i) => i['day'] == day && stale(i))) {
      await download(item);
    }
    // Use the existing day pack for maps, roadbook files and turn guidance.
    _active();
    final date = info['date'] as String;
    await library.download(event, day: date);
    _active();
    await refresh();
  }
}
