import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

const out = '../../marketing/output/presentation-client/raw/mobile';
final catalog = <String, Map<String, dynamic>>{
  for (final item in jsonDecode(
    File('../../marketing/presentation/mobile/audit.json').readAsStringSync(),
  ))
    item['id']: item,
};

/// Write the index atomically, so a separate editor can pick up finished shots.
Future<void> snap(
  WidgetTester t,
  GlobalKey key,
  String slug,
  String ids,
  String title,
  String caption, {
  int seconds = 5,
  String? role,
}) async {
  final features = ids.split(' ').map((s) => 'app.$s').toList();
  final feature = catalog[features.first]!;
  for (final id in features) {
    expect(catalog[id]?['chapter'], feature['chapter'], reason: id);
  }
  await t.pump(const Duration(milliseconds: 320));
  expect(t.takeException(), isNull);
  final layer =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  expect(layer.size.aspectRatio, inInclusiveRange(.4, .6));
  final stem = '${feature["chapter"].toString().padLeft(2, "0")}-$slug';
  await t.runAsync(() async {
    Directory(out).createSync(recursive: true);
    final image = await layer.toImage(pixelRatio: 936 / layer.size.width);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$out/$stem.png').writeAsBytesSync(png!.buffer.asUint8List());
    final manifest = File('$out/index.json');
    final List rows = manifest.existsSync()
        ? jsonDecode(manifest.readAsStringSync())
        : [];
    rows.removeWhere((r) => r['file'] == '$stem.png');
    rows.add({
      'file': '$stem.png',
      'chapter': feature['chapter'],
      'title': title,
      'caption': caption,
      'ids': features,
      'role': role ?? feature['role'],
      'seconds': seconds,
    });
    rows.sort((a, b) => a['file'].compareTo(b['file']));
    File('$out/index.next')
      ..writeAsStringSync(const JsonEncoder.withIndent('  ').convert(rows))
      ..renameSync(manifest.path);
  });
}

Future<GlobalKey> mount(WidgetTester t, Widget home, {bool day = false}) async {
  final key = GlobalKey();
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('fr', 'FR')],
        locale: const Locale('fr', 'FR'),
        theme: day ? HollyTheme.light : HollyTheme.dark,
        home: home,
      ),
    ),
  );
  await t.pumpAndSettle();
  return key;
}

Future<void> touch(WidgetTester t, Object item) async {
  final finder = item is String ? find.text(item) : item as Finder;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}
