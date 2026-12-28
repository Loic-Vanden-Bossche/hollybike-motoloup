import 'dart:io';
import 'dart:ui' as ui;

import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void loadVisualFonts() {
  final previousLocale = Intl.defaultLocale;
  tearDownAll(() => Intl.defaultLocale = previousLocale);
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    Intl.defaultLocale = 'fr_FR';
    await (FontLoader(
      'Inter',
    )..addFont(rootBundle.load('fonts/Inter-Variable.ttf'))).load();
    await (FontLoader(
      'Oswald',
    )..addFont(rootBundle.load('assets/ride_map/Oswald-Bold.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final dir = Platform.environment['HOLLYBIKE_VISUAL_DIR'];
  if (dir == null) return;
  final layer =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    await Directory(dir).create(recursive: true);
    final image = await layer.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}
