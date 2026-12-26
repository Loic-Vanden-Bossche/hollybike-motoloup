import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Printing inks for both the Flutter atlas and the WebGL street map.
class AtlasPaper {
  final bool day;
  const AtlasPaper(this.day);

  Color get land => day ? const Color(0xfff1ecd9) : const Color(0xff253639);
  Color get water => day ? const Color(0xffacd6d7) : const Color(0xff102b40);
  Color get paper => day ? const Color(0xfffff9e9) : const Color(0xff0c202a);
  Color get ink => day ? const Color(0xff234744) : const Color(0xffe6eddb);
  Color get edge => day ? const Color(0xff45665c) : const Color(0xff94b9b3);
  Color get shade => day ? const Color(0xff66553a) : const Color(0xff050d14);
  Color get light => day ? const Color(0xfffffbed) : const Color(0xff658a89);
  Color get trail => day ? const Color(0xff005950) : const Color(0xff6ef0d2);
  Color get copper => day ? const Color(0xff93401a) : const Color(0xffffc38e);
  Color get pin => day ? const Color(0xffef8345) : const Color(0xffffab6b);

  // The same hue becomes richer on the departments crossed by the ride.
  List<Color> get tints => day
      ? const [
          Color(0xffc2e0d1),
          Color(0xfff4e3ba),
          Color(0xffc9dfe4),
          Color(0xffdce4bc),
          Color(0xffefd0b9),
        ]
      : const [
          Color(0xff244d49),
          Color(0xff514639),
          Color(0xff29445a),
          Color(0xff394b39),
          Color(0xff533f3c),
        ];
  List<Color> get visited => day
      ? const [
          Color(0xff70bea9),
          Color(0xffe7be70),
          Color(0xff83bdca),
          Color(0xffa4c67f),
          Color(0xffe69d76),
        ]
      : const [
          Color(0xff176c63),
          Color(0xff826031),
          Color(0xff2e617d),
          Color(0xff546934),
          Color(0xff884e3b),
        ];

  Map<String, Object> toJson() {
    String hex(Color c) => '#${c.toARGB32().toRadixString(16).substring(2)}';
    return {
      'land': hex(land),
      'water': hex(water),
      'paper': hex(paper),
      'ink': hex(ink),
      'edge': hex(edge),
      'shade': hex(shade),
      'light': hex(light),
      'trail': hex(trail),
      'copper': hex(copper),
      'pin': hex(pin),
      'tints': tints.map(hex).toList(),
      'visited': visited.map(hex).toList(),
    };
  }
}

/// One fixed sheet over the map, so its grain doesn't swim when panning.
/// The thumbnail bakes this into its bounded image at the same time as the ink.
class AtlasSheet extends CustomPainter {
  final bool day;
  const AtlasSheet(this.day);

  static final _fibres = () {
    final random = math.Random(47);
    final lines = Float32List(1700 * 4);
    for (var i = 0; i < lines.length; i += 4) {
      lines[i] = random.nextDouble() * 128;
      lines[i + 1] = random.nextDouble() * 128;
      lines[i + 2] = lines[i] + .4 + random.nextDouble() * 1.7;
      lines[i + 3] = lines[i + 1] + random.nextDouble() - .5;
    }
    return lines;
  }();

  // One 128 dp tile per theme. The old full-page pass replayed 1,700
  // antialiased strokes per tile (over 27,000 strokes on a typical phone).
  static ui.ImageShader _grain(Color color) {
    final recorder = ui.PictureRecorder();
    final tile = Canvas(recorder)..scale(2);
    tile.drawRawPoints(
      ui.PointMode.lines,
      _fibres,
      Paint()
        ..strokeWidth = .65
        ..color = color.withValues(alpha: .09),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(256, 256);
    picture.dispose();
    final shader = ui.ImageShader(
      image,
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.diagonal3Values(.5, .5, 1).storage,
      filterQuality: FilterQuality.low,
    );
    image.dispose();
    return shader;
  }

  static final _light = _grain(const AtlasPaper(true).ink);
  static final _dark = _grain(const AtlasPaper(false).ink);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final palette = AtlasPaper(day);
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawRect(rect, Paint()..shader = day ? _light : _dark);
    // A faint squared ruling and the crease of a folded touring map.
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .55
      ..color = palette.ink.withValues(alpha: .12);
    for (var x = size.width / 2 % 32; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), ink);
    }
    for (var y = size.height / 2 % 32; y < size.height; y += 32) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), ink);
    }
    final fold = Rect.fromCenter(
      center: rect.center,
      width: 42,
      height: rect.height,
    );
    canvas.drawRect(
      fold,
      Paint()
        ..shader = LinearGradient(
          colors: [
            palette.shade.withValues(alpha: 0),
            palette.shade.withValues(alpha: .10),
            palette.light.withValues(alpha: .20),
            palette.light.withValues(alpha: 0),
          ],
          stops: const [0, .48, .53, 1],
        ).createShader(fold),
    );
    ink
      ..strokeWidth = .8
      ..color = palette.ink.withValues(alpha: .32);
    canvas.drawRect(rect.deflate(6), ink);
    for (double x = 16; x < size.width - 12; x += 16) {
      final tick = x % 64 == 0 ? 6.0 : 3.0;
      canvas.drawLine(Offset(x, 6), Offset(x, 6 + tick), ink);
      canvas.drawLine(
        Offset(x, size.height - 6),
        Offset(x, size.height - 6 - tick),
        ink,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(AtlasSheet old) => day != old.day;
}
