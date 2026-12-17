// From packages/app run:
// flutter test --no-pub tool/render_brand.dart
// dart run flutter_native_splash:create
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/theme/widgets/holly_mark.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

const _main = 'android/app/src/main';
const _res = '$_main/res';

Future<Uint8List> _render(
  int width,
  int height,
  void Function(Canvas) draw,
) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final picture = recorder.endRecording();
  final frame = await picture.toImage(width, height);
  final bytes = await frame.toByteData(format: ui.ImageByteFormat.png);
  frame.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

Future<Uint8List> _icon(
  int pixels,
  double markSize, {
  bool tile = false,
  bool opaque = false,
  bool round = false,
}) {
  return _render(pixels, pixels, (canvas) {
    final rect = Offset.zero & Size.square(pixels.toDouble());
    if (opaque) {
      final backdrop = Paint()..color = const Color(0xff092530);
      if (round) {
        canvas.drawOval(rect, backdrop);
      } else {
        canvas.drawRect(rect, backdrop);
      }
    }
    final inset = (pixels - markSize) / 2;
    canvas.translate(inset, inset);
    HollyMarkPainter(background: tile).paint(canvas, Size.square(markSize));
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Render HollyBike launcher and splash artwork', () async {
    await (FontLoader(
      'Inter',
    )..addFont(rootBundle.load('fonts/Inter-Variable.ttf'))).load();
    await File('assets/icon/icon.png')
        .writeAsBytes(await _icon(1152, 560, tile: true));
    final title = TextPainter(
      text: hollyWordmark(HollyTheme.dark.colorScheme),
      textDirection: TextDirection.ltr,
    )..layout();
    await File('assets/icon/brand.png').writeAsBytes(
      await _render(800, 320, (canvas) {
        canvas.translate(400, 160);
        canvas.scale(4);
        title.paint(canvas, Offset(-title.width / 2, -title.height / 2));
      }),
    );
    title.dispose();

    // Adaptive icons use a 108 dp canvas. Keep the motif inside the safe circle.
    await File('$_res/drawable-xxxhdpi/ic_launcher_foreground.png')
        .writeAsBytes(await _icon(432, 272));
    await File('$_main/ic_launcher-playstore.png')
        .writeAsBytes(await _icon(512, 480, opaque: true));
    for (final (density, px) in [
      ('mdpi', 48),
      ('hdpi', 72),
      ('xhdpi', 96),
      ('xxhdpi', 144),
      ('xxxhdpi', 192),
    ]) {
      for (final round in [false, true]) {
        final bytes = await _icon(px, px * .94, opaque: true, round: round);
        final name = round ? 'ic_launcher_round' : 'ic_launcher';
        await File('$_res/mipmap-$density/$name.webp')
            .writeAsBytes(img.encodeWebP(img.decodePng(bytes)!));
      }
    }
  });
}
