import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:hollybike/journey/map_palette.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:material_ui/material_ui.dart';

part 'atlas_paper.g.dart';

@JsonLiteral('../../../assets/ride_map/atlas_paper.json', asConst: true)
Map<String, dynamic> get atlasInks => _$atlasInksJsonLiteral;

/// Printing inks for both the Flutter atlas and the WebGL street map.
class AtlasPaper {
  static final _day = AtlasPaper._(true, null);
  static final _night = AtlasPaper._(false, null);
  factory AtlasPaper(ColorScheme colors) {
    final day = colors.brightness == Brightness.light;
    final club = mapPalette(colors);
    if (club == null) return day ? _day : _night;
    return AtlasPaper._(day, club);
  }

  final bool day;
  final MapPalette? club;
  AtlasPaper._(this.day, this.club);

  // Keep the journal bitmap when filters rebuild the same atlas. A new
  // palette invalidates it even if the club changes within the same mode.
  @override
  bool operator ==(Object other) =>
      other is AtlasPaper && day == other.day && club == other.club;
  @override
  int get hashCode => Object.hash(day, club);

  late final Map<String, dynamic> _palette = club == null
      ? atlasInks[day ? 'day' : 'night']
      : _clubInks(club!);

  Map<String, dynamic> _clubInks(MapPalette p) {
    final colors = p.web;
    String tint(Color color, double weight) =>
        '#${(Color.lerp(p.surface, color, weight)!.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    // Five neighbouring departments can share a border. Vary intensity
    // within each hue and reserve the deeper tints for visited areas.
    List<String> regions(double base) => [
      tint(p.accent, base),
      tint(p.action, base + .045),
      tint(p.accent, base + .09),
      tint(p.action, base + .135),
      tint(p.accent, base + .18),
    ];
    return {
      'club': colors,
      'land': colors['surface'],
      'water': tint(p.muted, .32),
      'paper': colors['base'],
      'ink': colors['ink'],
      'edge': colors['muted'],
      'shade': colors[day ? 'ink' : 'base'],
      'light': colors[day ? 'surface' : 'accent'],
      'trail': colors['accent'],
      'copper': colors['action'],
      'pin': colors['action'],
      'tints': regions(.035),
      'visited': regions(.26),
    };
  }

  static Color _color(String hex) =>
      Color(0xff000000 | int.parse(hex.substring(1), radix: 16));

  List<Color> _swatches(String key) =>
      List.unmodifiable((_palette[key] as List).cast<String>().map(_color));

  late final land = _color(_palette['land']);
  late final water = _color(_palette['water']);
  late final paper = _color(_palette['paper']);
  late final ink = _color(_palette['ink']);
  late final edge = _color(_palette['edge']);
  late final shade = _color(_palette['shade']);
  late final light = _color(_palette['light']);
  late final trail = _color(_palette['trail']);
  late final copper = _color(_palette['copper']);
  late final pin = _color(_palette['pin']);
  late final tints = _swatches('tints');
  late final visited = _swatches('visited');

  Map<String, dynamic> toJson() => _palette;
}

/// One fixed sheet over the map, so its grain doesn't swim when panning.
/// The thumbnail bakes this into its bounded image at the same time as the ink.
class AtlasSheet extends CustomPainter {
  final AtlasPaper palette;
  const AtlasSheet(this.palette);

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

  // One 128 dp mask shared by all themes. The old full-page pass replayed 1,700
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

  static final _mask = _grain(Colors.white);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = _mask
        ..colorFilter = ColorFilter.mode(palette.ink, BlendMode.srcIn),
    );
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
  bool shouldRepaint(AtlasSheet old) => palette != old.palette;
}
