import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/offline/pack.dart';

/// One independent segment. Gaps between two recorded lines are never routed.
class AutoTrack {
  final Pack pack;
  final int index, line;
  final String key;

  AutoTrack(this.pack, this.index, this.line, String account)
    : key = sha256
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
  dirs.sort((a, b) => b.path.compareTo(a.path));
  final result = <AutoTrack>[];
  final seen = <(int, int?, int)>{};
  for (final dir in dirs) {
    final pack = await Pack.open(dir, routesOnly: true);
    if (pack == null) continue;
    try {
      for (final (index, step) in pack.steps.indexed) {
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
        for (var line = 0; line < count; line++) {
          result.add(AutoTrack(pack, index, line, account));
          if (result.length == 6) return result;
        }
      }
    } catch (_) {
      // An unreadable manifest must not hide valid downloads.
      continue;
    }
  }
  return result;
}
