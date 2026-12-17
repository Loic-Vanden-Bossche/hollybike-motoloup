import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Le reflet du bouton laisse les quatre coins transparents', (
    tester,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          key: key,
          child: const CopperFinish(child: SizedBox(width: 120, height: 48)),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!;
    });
    int alpha(int x, int y) => bytes!.getUint8(4 * (y * 120 + x) + 3);
    for (final y in [0, 47]) {
      expect(alpha(0, y), 0);
      expect(alpha(119, y), 0);
      expect(alpha(60, y), greaterThan(0));
    }
  });
}
