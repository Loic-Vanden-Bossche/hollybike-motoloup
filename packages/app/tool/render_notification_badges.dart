// From packages/app run flutter test --no-pub tool/render_notification_badges.dart
// Generate once. No font loading or image downloads when a push arrives.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/theme/widgets/holly_mark.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('render the Android notification badges', () async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    final output = await Directory('android/app/src/main/res/drawable-nodpi')
        .create(recursive: true);
    for (final (name, glyph) in const <(String, IconData?)>[
      ('private', null),
      ('club', Icons.two_wheeler_rounded),
      ('registration', Icons.how_to_reg_rounded),
      ('offer', Icons.event_seat_rounded),
      ('changes', Icons.edit_calendar_rounded),
      ('day', Icons.download_rounded),
      ('hour', Icons.alarm_rounded),
      ('weather', Icons.thunderstorm_rounded),
      ('recap', Icons.photo_library_rounded),
    ]) {
      const filter = String.fromEnvironment('BADGE');
      if (filter.isNotEmpty && filter != name) continue;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(3);
      const HollyMarkPainter().paint(canvas, Size.square(64));
      if (glyph != null) {
        const center = Offset(51, 49);
        const ink = Color(0xff09212d);
        final urgent = name == 'hour' || name == 'offer' || name == 'weather';
        canvas.drawCircle(center, 16, Paint()..color = ink);
        canvas.drawCircle(
          center,
          14,
          Paint()
            ..color = urgent
                ? const Color(0xffffaa71)
                : const Color(0xff72efd2),
        );
        final icon = TextPainter(
          text: TextSpan(
            text: String.fromCharCode(glyph.codePoint),
            style: TextStyle(
              fontFamily: glyph.fontFamily,
              fontSize: 19,
              color: ink,
              height: 1,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        icon.paint(canvas, center - Offset(icon.width / 2, icon.height / 2));
        icon.dispose();
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(204, 198);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('${output.path}/hb_notice_$name.png')
          .writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
      picture.dispose();
    }
  });
}
