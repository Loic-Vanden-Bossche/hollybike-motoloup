import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/offline/pack.dart';

/// One preference in the current account's offline folder. It deliberately
/// follows a step across re-downloads and duplicate day/whole-trip packs.
String autoStep(Pack pack, int index) =>
    jsonEncode([pack.id, pack.steps[index]['id'], pack.steps[index]['route']]);

File _pinFile(Directory root) => File('${root.path}/auto-step');

Future<String?> pinnedAutoStep(Directory root) async {
  try {
    return await _pinFile(root).readAsString();
  } on FileSystemException {
    return null;
  }
}

Future<void> pinAutoStep(Directory root, String? step) async {
  final file = _pinFile(root);
  if (step == null) {
    if (await file.exists()) await file.delete();
  } else {
    await file.writeAsString(step, flush: true);
  }
}

/// One independent segment. Gaps between two recorded lines are never routed.
class AutoTrack {
  final Pack pack;
  final int index, line;
  final String key;

  final bool pinned;
  AutoTrack(
    this.pack,
    this.index,
    this.line,
    String account, {
    this.pinned = false,
  }) : key = sha256
           .convert(
             utf8.encode(
               jsonEncode([
                 account,
                 pack.saved.millisecondsSinceEpoch,
                 pack.id,
                 pack.day,
                 pack.steps[index]['route'],
                 pack.steps[index]['id'],
                 index,
                 line,
               ]),
             ),
           )
           .toString();

  Map get step => pack.steps[index];
  bool get split => step['lines'] > 1;
  String get title =>
      split ? "${step['name']} · Tronçon ${line + 1}" : step['name'] as String;

  Map<String, String> get summary => {
    'key': key,
    'title': title,
    'detail': [
      if (pinned) 'Épinglé',
      'Hors ligne',
      if (step['meters'] case final num meters when !split)
        guideDistance(meters.toDouble()),
      if (step['name'] != pack.title) pack.title,
    ].join(' · '),
  };

  Future<GuideRoute> read() async {
    final lines = await pack.lines(index);
    if (lines.length != step['lines']) throw const FormatException();
    return GuideRoute.read({
      'points': lines[line],
      if (!split) 'schedule': ?step['schedule'],
      'navigation': ?(step['navigation'] as List?)?.elementAtOrNull(line),
    });
  }
}

/// Access only completed downloads in the current account. Restoring an
/// OfflineLibrary here would repair open journals and remove staged downloads
/// owned by the phone's engine. The car never gets a filesystem path.
Future<List<AutoTrack>> autoTracks(Directory root, String account) async {
  if (!await root.exists()) return [];
  final dirs = await root
      .list(followLinks: false)
      .where(
        (entry) =>
            entry is Directory &&
            RegExp(
              r'^ride-\d+$',
            ).hasMatch(entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty)),
      )
      .cast<Directory>()
      .toList();
  int stamp(Directory dir) => int.tryParse(dir.path.split('-').last) ?? 0;
  dirs.sort((a, b) => stamp(b).compareTo(stamp(a)));
  final preferred = await pinnedAutoStep(root);
  final pinned = <AutoTrack>[];
  final result = <AutoTrack>[];
  final seen = <(int, int?, int)>{};
  for (final dir in dirs) {
    final pack = await Pack.open(dir, routesOnly: true);
    if (pack == null) continue;
    try {
      for (final (index, step) in pack.steps.indexed) {
        if ((step['activity'] ?? pack.data['activity'] ?? 'moto') != 'moto') {
          continue;
        }
        final count = step['lines'];
        if (count is! int ||
            count < 1 ||
            count > 300 ||
            step['name'] is! String ||
            (step['name'] as String).trim().isEmpty ||
            pack.id <= 0 ||
            pack.owner <= 0 ||
            pack.title.trim().isEmpty) {
          continue;
        }
        // A trip may have been downloaded both as a whole and by day.
        final id = step['id'] as int?;
        if (!seen.add((pack.id, id, step['route'] as int))) continue;
        final first = preferred != null && preferred == autoStep(pack, index);
        for (var line = 0; line < count; line++) {
          (first ? pinned : result).add(
            AutoTrack(pack, index, line, account, pinned: first),
          );
        }
      }
    } catch (_) {
      // An unreadable manifest must not hide valid downloads.
      continue;
    }
  }
  return [...pinned, ...result];
}
