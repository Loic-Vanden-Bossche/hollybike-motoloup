import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'capture.dart';
export '../../test/event/visual_helpers.dart' show loadVisualFonts;

// Camera marks are attached to production widgets already exercised by the
// repository's visual tests. Additional marks observe the intervening gestures.
final _marks = {
  for (final line in File(
    '../../marketing/presentation/mobile/shots.txt',
  ).readAsLinesSync())
    if (line.isNotEmpty && !line.startsWith('#'))
      line.split('|').first: line.split('|').skip(1).toList(),
};
Future<void> capture(WidgetTester t, GlobalKey key, String name) async {
  final entry = _marks[name];
  if (entry == null) return;
  final [slug, ids, title, caption] = entry;
  await snap(
    t,
    key,
    slug,
    ids,
    title,
    caption,
    seconds: caption.length > 86 ? 7 : 5,
  );
}
