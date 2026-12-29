import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'club_copy.dart';
import 'solo_plan.dart';

const terrainKinds = {
  'barrier': 'Barrière',
  'works': 'Travaux',
  'mud': 'Boue',
  'carry': 'Portage',
  'water': 'Point d’eau',
  'other': 'Autre constat',
};

/// Files remain in the private ride directory. The general backup never
/// reads them. Only an explicit selection on the masked copy can send one.
class FieldNote {
  final String id, kind, text;
  final int observed;
  final Point point;
  final String? media;
  const FieldNote(
    this.id,
    this.kind,
    this.text,
    this.observed,
    this.point, {
    this.media,
  });

  static final _id = RegExp(r'^[a-f0-9]{32}$');
  static const limit = 2 * 1024 * 1024;

  static Future<List<FieldNote>> read(Directory dir) async {
    final notes = <FieldNote>[];
    if (!await dir.exists()) return notes;
    await for (final entry in dir.list(followLinks: false)) {
      final match = RegExp(r'^terrain-([a-f0-9]{32})\.json$')
          .firstMatch(entry.uri.pathSegments.last);
      if (entry is! File || match == null) continue;
      final data = jsonDecode(await entry.readAsString());
      final id = match.group(1)!;
      final point = (data['point'] as List)
          .map((v) => (v as num).toDouble())
          .toList();
      if (point.length != 2 ||
          point[0].abs() > 180 ||
          point[1].abs() > 85 ||
          !terrainKinds.containsKey(data['kind']) ||
          !const {null, 'photo', 'audio'}.contains(data['media'])) {
        throw const FormatException('Note de terrain illisible.');
      }
      notes.add(
        FieldNote(
          id,
          data['kind'],
          data['text'],
          data['observed'],
          point,
          media: data['media'],
        ),
      );
    }
    return notes..sort((a, b) => a.observed.compareTo(b.observed));
  }

  static Future<FieldNote> add(
    Directory dir,
    String kind,
    String text,
    Point p, {
    String? media,
    Uint8List? bytes,
  }) async {
    if (!terrainKinds.containsKey(kind) ||
        p.length < 2 ||
        !p[0].isFinite ||
        !p[1].isFinite ||
        p[0].abs() > 180 ||
        p[1].abs() > 85 ||
        (bytes == null) != (media == null) ||
        !const {null, 'photo', 'audio'}.contains(media) ||
        text.trim().length > 600 ||
        (bytes == null && text.trim().isEmpty)) {
      throw const FormatException('Vérifiez la note et son emplacement.');
    }
    if (bytes != null && (bytes.isEmpty || bytes.length > limit)) {
      throw const FormatException('Média limité à 2 Mo.');
    }
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final note = FieldNote(
      id,
      kind,
      text.trim(),
      DateTime.now().millisecondsSinceEpoch,
      [p[0], p[1]],
      media: media,
    );
    final file = note._file(dir, 'json');
    final temp = File('${file.path}.tmp');
    try {
      if (bytes != null) {
        await note._file(dir, 'bin').writeAsBytes(bytes, flush: true);
      }
      await temp.writeAsString(jsonEncode(note._fields), flush: true);
      await temp.rename(file.path);
      return note;
    } catch (_) {
      await note.remove(dir);
      rethrow;
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  File _file(Directory dir, String ext) {
    if (!_id.hasMatch(id)) throw const FormatException();
    return File('${dir.path}/terrain-$id.$ext');
  }

  Future<void> remove(Directory dir) async {
    for (final ext in ['json', 'bin']) {
      final f = _file(dir, ext);
      if (await f.exists()) await f.delete();
    }
  }

  Future<Uint8List> bytes(Directory dir) async {
    final f = _file(dir, 'bin');
    if (await f.length() > limit) {
      throw const FormatException('Média limité à 2 Mo.');
    }
    return f.readAsBytes();
  }

  Map<String, dynamic> get _fields => {
    'kind': kind,
    'text': text,
    'point': point,
    'observed': observed,
    'media': ?media,
  };

  Future<Map<String, dynamic>> share(Directory dir, String activity) async => {
    ..._fields,
    'action': 'observe',
    'activity': activity,
    'clientId': id,
    if (media != null) 'payload': base64Encode(await bytes(dir)),
  };

  static List<FieldNote> visible(List<FieldNote> notes, ClubCopy copy) {
    if (notes.isEmpty) return [];
    final vertices = {
      for (final line in copy.lines)
        for (final p in line) (p[0], p[1]),
    };
    return notes
        .where((n) => vertices.contains((n.point[0], n.point[1])))
        .toList();
  }
}
