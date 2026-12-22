import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

import '../../theme/widgets/holly_mark.dart';
import 'film_path.dart';
import 'ride_film.dart';

const _ink = Color(0xff06121b);
const _mint = Color(0xff63ffdc);
const _copper = Color(0xffff9a5c);
const _white = Color(0xfff3faf9);
const _fog = Color(0xffb3cbd2);
const _page = Rect.fromLTWH(0, 0, 360, 640);

double _ease(double t) {
  t = t.clamp(0, 1);
  return t * t * (3 - 2 * t);
}

/// Both playback and MP4 use this renderer. Time is supplied by the caller,
/// never a running timer, so encoder speed cannot change the edit.
class FilmPainter extends CustomPainter {
  final RideFilm film;
  final double time;
  FilmPainter(this.film, this.time);

  @override
  bool shouldRepaint(FilmPainter oldDelegate) =>
      oldDelegate.time != time || oldDelegate.film != film;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 640);
    canvas.clipRect(_page);
    _Frame(canvas, film, time).draw();
    canvas.restore();
  }

  Future<ui.Image> frame() {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), const Size(720, 1280));
    final picture = recorder.endRecording();
    try {
      return picture.toImage(720, 1280);
    } finally {
      picture.dispose();
    }
  }
}

class _Frame {
  final Canvas c;
  final RideFilm film;
  final double t;
  _Frame(this.c, this.film, this.t);
  late final FilmMoment moment = film.moment(t);
  late final double p = moment.progress;
  late final FilmPath path = film.path;

  void text(
    String s,
    double y,
    double size, {
    double x = 26,
    double width = 308,
    Color color = _white,
    double weight = 700,
    double spacing = 0,
    int lines = 1,
    bool center = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: size,
          letterSpacing: spacing,
          height: 1.13,
          fontVariations: [ui.FontVariation('wght', weight)],
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: center ? TextAlign.center : TextAlign.left,
      maxLines: lines,
      ellipsis: '…',
    )..layout(minWidth: width, maxWidth: width);
    tp.paint(c, Offset(x, y));
    tp.dispose();
  }

  void fade(double alpha, void Function() paint) {
    if (alpha <= 0) return;
    if (alpha >= 1) {
      paint();
      return;
    }
    c.saveLayer(_page, Paint()..color = _white.withValues(alpha: alpha));
    paint();
    c.restore();
  }

  void wash(List<Color> colors, List<double> stops) {
    c.drawRect(
      _page,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 640),
          colors,
          stops,
        ),
    );
  }

  void wordmark() {
    c.save();
    c.translate(23, 31);
    HollyMarkPainter(
      progress: _ease(t / .95),
      background: false,
    ).paint(c, const Size.square(36));
    c.restore();
    text('HOLLYBIKE', 42, 12, x: 65, width: 190, spacing: 2.1, weight: 850);
  }

  late final ui.Image? hero = film.cover ?? film.shots.firstOrNull?.image;
  late final String group =
      '${film.participants} participant${film.participants == 1 ? '' : 's'}';

  void face(int i, Offset center, double radius, {Color rim = _mint}) {
    final image = i < film.avatars.length ? film.avatars[i] : null;
    final box = Rect.fromCircle(center: center, radius: radius);
    c.drawCircle(center, radius + 2, Paint()..color = _ink);
    c.drawCircle(center, radius + 1, Paint()..color = rim);
    if (image != null) {
      c.save();
      c.clipPath(Path()..addOval(box));
      photo(image, box, 0);
      c.restore();
    } else {
      c.drawCircle(center, radius, Paint()..color = const Color(0xff10353d));
      text(
        film.credits[i].trim().characters.take(1).toString().toUpperCase(),
        center.dy - radius * .55,
        radius,
        x: box.left,
        width: radius * 2,
        center: true,
        color: rim,
      );
    }
  }

  void cast(double y, {double start = 0}) {
    final count = math.min(film.credits.length, 5);
    for (var i = 0; i < count; i++) {
      final k = _ease((t - start - i * .12) / .56);
      face(i, Offset(40 + i * 22, y + 9 * (1 - k)), 10 + 3 * k);
    }
    final left = 42.0 + count * 22;
    text(group, y - 7, 13, x: left, width: 332 - left, weight: 650);
  }

  void draw() {
    c.drawRect(_page, Paint()..color = _ink);
    final intro = 1 - _ease((t - 3.65) / 1.35);
    final end = _ease((t - film.recap + .5) / .9);
    final credits = _ease((t - film.recap - RideFilm.figures + .5) / .9);
    final shot = moment.shot;
    final mix = shot == null
        ? 0.0
        : _ease(moment.phase * 4.5) * _ease((1 - moment.phase) * 4.5);
    final cover = path.empty ? 1.0 : 1 - _ease((t - 2.45) / 1.95);
    if (mix < 1) {
      if (!path.empty && (cover < 1 || hero == null)) map(intro, end);
      if (hero != null && cover > 0) {
        fade(
          cover,
          () => photo(hero!, _page, path.empty ? t / film.seconds : t / 4),
        );
      }
      wash(
        [
          const Color(0xe206121b),
          const Color(0x0806121b),
          const Color(0x0406121b),
          const Color(0xf906121b),
        ],
        [0, .28, .58, 1],
      );
    }
    if (intro > 0) {
      fade(intro, () {
        wash([const Color(0x0006121b), const Color(0xf006121b)], [.32, .85]);
        c.save();
        c.translate(0, 20 * (1 - _ease(t / 1.2)) - 16 * (1 - intro));
        c.drawLine(
          const Offset(27, 351),
          Offset(27 + 42 * _ease(t / .85), 351),
          Paint()
            ..color = _copper
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round,
        );
        text(film.date.toUpperCase(), 370, 11, color: _mint, spacing: 2);
        text(
          film.title,
          397,
          film.title.length > 85
              ? 20
              : film.title.length > 42
              ? 24
              : 34,
          lines: film.title.length > 85
              ? 6
              : film.title.length > 42
              ? 5
              : 4,
          weight: 850,
          spacing: -1,
        );
        cast(564, start: .45);
        c.restore();
      });
    }
    fade((1 - intro) * (1 - end), () {
      if (!path.empty && mix < 1) fade(1 - mix, dashboard);
      if (shot != null) fade(mix, () => memory(shot));
      if (path.empty && film.shots.isEmpty && film.credits.isNotEmpty) {
        final phase = (t - RideFilm.opening) / (film.recap - RideFilm.opening);
        final pages = math.min(5, film.credits.length);
        final i = (phase * pages).floor().clamp(0, pages - 1);
        fade(
          _ease((phase * pages - i) * 5) * _ease((i + 1 - phase * pages) * 5),
          () {
            face(i, const Offset(180, 445), 40);
            text(film.credits[i], 507, 24, center: true);
          },
        );
      }
    });
    if (end > 0) {
      c.drawRect(_page, Paint()..color = _ink.withValues(alpha: .76 * end));
      fade(end * (1 - credits), stats);
      fade(credits, roll);
    }
    wordmark();
    if (film.terrain != null && mix < 1 && (cover < 1 || hero == null)) {
      text('Relief © Mapzen', 607, 9, color: _fog, weight: 500, center: true);
    }
  }

  void memory(int i) {
    final item = film.shots[i];
    final phase = moment.phase;
    final image = item.image;
    final ratio = image.width / image.height;
    // A wide landscape keeps its composition across the whole screen.
    // Use the photograph itself to provide colour outside the frame.
    if (ratio > .82) {
      photo(image, _page, phase + 1.4);
      c.drawRect(_page, Paint()..color = const Color(0xc806121b));
      final h = 360 / ratio;
      final frame = Rect.fromCenter(
        center: Offset(180, 322 - 10 * phase),
        width: 360,
        height: h,
      );
      photo(image, frame, phase);
    } else {
      photo(image, _page, phase);
    }
    wash(
      [
        const Color(0xe806121b),
        const Color(0x0006121b),
        const Color(0x0006121b),
        const Color(0xfa06121b),
      ],
      [0, .21, .65, .95],
    );
    c.save();
    c.translate(0, 13 * (1 - _ease(phase * 4)));
    text(
      'SOUVENIR   ${(i + 1).toString().padLeft(2, '0')}  /  ${film.shots.length}',
      495,
      10,
      color: _mint,
      spacing: 2,
    );
    final owner = item.owner;
    if (owner != null && owner >= 0 && owner < film.credits.length) {
      face(owner, const Offset(44, 539), 17, rim: _copper);
      text(film.credits[owner], 527, 19, x: 74, width: 260, weight: 780);
    } else {
      text(film.date, 527, 19);
    }
    if (item.stop != null) text(km, 565, 13, color: _fog);
    c.restore();
  }

  String get km =>
      '${(p * path.length / 1000).toStringAsFixed(1).replaceFirst('.', ',')} km';

  void dashboard() {
    if (path.legs.isNotEmpty) {
      final index = path.cursor(p).$1;
      text(
        'ÉTAPE  ${index + 1}  /  ${path.legs.length}',
        91,
        10,
        spacing: 2,
        color: _mint,
      );
      text(
        index < film.stages.length ? film.stages[index] : 'Sur la route',
        111,
        21,
        lines: 2,
        weight: 810,
        spacing: -.45,
      );
      text(km, 514, 32, weight: 850, spacing: -1);
      final bar = Paint()
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;
      c.drawLine(
        const Offset(27, 574),
        const Offset(333, 574),
        bar..color = const Color(0xff425560),
      );
      c.drawLine(
        const Offset(27, 574),
        Offset(27 + 306 * p, 574),
        bar..color = _mint,
      );
      for (final item in film.shots) {
        if (item.stop != null) {
          c.drawCircle(
            Offset(27 + 306 * item.stop!, 574),
            2.4,
            Paint()..color = _white,
          );
        }
      }
      c.drawCircle(Offset(27 + 306 * p, 574), 4, Paint()..color = _copper);
    } else {
      text('LE GROUPE', 91, 11, spacing: 2, color: _mint);
      cast(550);
    }
  }

  void photo(ui.Image image, Rect dest, double phase) {
    final size = Size(image.width.toDouble(), image.height.toDouble());
    final crop = applyBoxFit(BoxFit.cover, size, dest.size).source;
    final rect = Alignment.center.inscribe(
      crop / (1 + phase * .06),
      Offset.zero & size,
    );
    c.drawImageRect(
      image,
      rect,
      dest,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  void stats() {
    final elapsed = t - film.recap;
    text('La sortie en chiffres', 119, 25, weight: 800, spacing: -.7);
    final values = [
      if (path.length > 0 && !film.incomplete)
        (path.length / 1000, 'Itinéraire prévu', ' km'),
      (film.participants.toDouble(), 'Inscrits', ''),
      if (film.shots.isNotEmpty)
        (film.shots.length.toDouble(), 'Photos du film', ''),
      if (path.legs.length > 1) (path.legs.length.toDouble(), 'Étapes', ''),
    ];
    for (final (i, metric) in values.indexed) {
      final progress = _ease((elapsed - i * .22) / 1.45);
      final y = 181.0 + i * 95;
      final value = (metric.$1 * progress)
          .toStringAsFixed(metric.$3.isEmpty ? 0 : 1)
          .replaceFirst('.', ',');
      text(
        '$value${metric.$3}',
        y,
        39,
        weight: 820,
        spacing: -1,
        color: i == 0 ? _mint : _white,
      );
      text(metric.$2, y + 49, 15, color: _fog, weight: 550);
    }
  }

  void roll() {
    final names = film.credits;
    final phase = ((t - film.recap - RideFilm.figures) / film.roll).clamp(
      0.0,
      1.0,
    );
    text(
      'Ensemble sur la route',
      108,
      25,
      center: true,
      weight: 840,
      spacing: -.85,
    );
    text(group.toUpperCase(), 150, 11, color: _mint, spacing: 2, center: true);
    final columns = names.length > 6 ? 2 : 1;
    final rows = (names.length / columns).ceil();
    final offset = rows > 7
        ? 210 - (rows - 7) * 44 * _ease((phase - .08) / .84)
        : 342 - (rows - 1) * 22 - 12 * phase;
    final first = math.max(0, ((180 - offset) / 44).floor());
    for (var i = first * columns; i < names.length; i++) {
      final y = offset + (i ~/ columns) * 44;
      if (y > 504) break;
      if (y < 186) continue;
      final x = columns == 1 ? 68.0 : 24.0 + (i % 2) * 162;
      final k = _ease((y - 186) / 24) * _ease((504 - y) / 24);
      if (k == 0) continue;
      face(i, Offset(x + 14, y), 14 * k, rim: i.isEven ? _mint : _copper);
      text(
        names[i],
        y - 8,
        columns == 1 ? 16 : 13,
        x: x + 38,
        width: columns == 1 ? 196 : 114,
        color: _white.withValues(alpha: k),
        weight: 680,
      );
    }
    text('À LA PROCHAINE', 549, 11, color: _copper, center: true, spacing: 2.5);
  }

  void map(double intro, double end) {
    final terrain = film.terrain;
    final angle =
        -.39 + .86 * p + .23 * math.sin(7 * p) + .06 * math.sin(t * .45);
    final a = math.cos(angle);
    final b = math.sin(angle);
    final follow = (1 - intro) * (1 - end);
    final zoom =
        210 +
        32 * _ease(t / 4) +
        (path.legs.isEmpty ? 0 : (518 + 126 * math.sin(p * 10)) * follow);
    var focus = Offset.zero;
    if (path.legs.isNotEmpty) {
      for (var i = -5; i <= 5; i++) {
        focus += path.focus((p + i * .009).clamp(0, 1)) / 11;
      }
    }
    final look = focus * follow * .92;
    final base = (terrain?.height(look) ?? 0) * follow + intro * .042;
    Offset project(Offset xy, double z) {
      final v = xy - look;
      final x = v.dx * a - v.dy * b;
      final y = v.dy * a + v.dx * b;
      final scale = zoom / (1 - y * .4).clamp(.24, 2.4);
      return Offset(
        180 + x * scale,
        333 -
            108 * intro +
            (y * (.76 - .18 * follow) - (z - base) * .92) * scale,
      );
    }

    if (terrain != null) {
      terrain.draw(c, project);
    } else {
      wash([const Color(0xff0d333c), _ink], [0, 1]);
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x2353d7c1)
        ..strokeWidth = .65;
      for (var i = 0; i < 38; i++) {
        final y = 55 + i * 13.0 + 16 * math.sin(i / 6 + t / 4);
        final curve = Path()
          ..moveTo(-20, y)
          ..cubicTo(105, y - 135, 250, y + 100, 390, y - 82);
        c.drawPath(curve, line);
      }
    }
    wash(
      [
        const Color(0xff081b25),
        const Color(0x38298285),
        const Color(0x0006131c),
        const Color(0x0006131c),
        _ink,
      ],
      [0, .24, .38, .61, .91],
    );
    Offset pin(Offset local) => project(local, terrain?.height(local) ?? 0);
    final route = Path();
    final traveled = Path();
    var distance = 0.0;
    for (final l in path.legs) {
      final start = pin(path.local(l.first.xy));
      route.moveTo(start.dx, start.dy);
      traveled.moveTo(start.dx, start.dy);
      final target = path.length * p - distance;
      for (var i = 1; i < l.length; i++) {
        final q = pin(path.local(l[i].xy));
        route.lineTo(q.dx, q.dy);
        if (l[i].at <= target) {
          traveled.lineTo(q.dx, q.dy);
        } else if (l[i - 1].at < target) {
          final tip = pin(path.local(between(l[i - 1], l[i], target)));
          traveled.lineTo(tip.dx, tip.dy);
        }
      }
      distance += l.last.at;
    }

    if (path.legs.isEmpty) {
      // Draw the actual recorded lines when there was no planned route.
      for (final line in path.riders) {
        for (final (i, sample) in line.indexed) {
          final q = pin(path.local(sample.xy));
          if (i == 0 || sample.at - line[i - 1].at > 180000) {
            route.moveTo(q.dx, q.dy);
          } else {
            route.lineTo(q.dx, q.dy);
          }
        }
      }
    }
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    c.drawPath(
      route,
      brush
        ..color = const Color(0xaa041923)
        ..strokeWidth = 6,
    );
    c.drawPath(
      route,
      brush
        ..color = Color.lerp(const Color(0xffbbe0dc), _mint, intro + end)!
        ..strokeWidth = 2.6,
    );
    c.drawPath(
      traveled,
      brush
        ..color = const Color(0x4356ffce)
        ..strokeWidth = 9,
    );
    c.drawPath(
      traveled,
      brush
        ..color = _mint
        ..strokeWidth = 3.8,
    );
    void dot(Offset v, Color color, double r) {
      c.drawCircle(v, r * 2.7, Paint()..color = color.withValues(alpha: .24));
      c.drawCircle(v, r + 2, Paint()..color = _ink);
      c.drawCircle(v, r, Paint()..color = color);
    }

    if (path.legs.isNotEmpty) {
      dot(pin(path.focus(1)), _copper, 4);
      dot(pin(path.focus(p)), _mint, 5.5 + math.sin(5 * t) * .7);
    }
    final active = <int, Offset>{};
    for (final (i, line) in path.riders.indexed) {
      final rider = path.riderAt(line, p);
      if (rider == null) continue;
      final q = pin(rider);
      if (!const Rect.fromLTRB(17, 232, 343, 483).contains(q)) continue;
      final owner = i < film.trackOwners.length ? film.trackOwners[i] : null;
      if (owner == null || owner < 0 || owner >= film.credits.length) {
        dot(q, _white, 3.2);
      } else {
        active[owner] = q;
      }
    }
    // A rotating close-up gives tightly grouped riders room without moving their GPS pins.
    if (active.isEmpty || follow < .15) return;
    final slot = p * active.length;
    final chosen = active.keys.elementAt(
      math.min(slot.floor(), active.length - 1),
    );
    final pins = <Offset>[];
    for (final entry in active.entries) {
      if (entry.key == chosen) continue;
      final q = entry.value;
      if (pins.any((a) => (a - q).distanceSquared < 960)) {
        dot(q, _white, 2.2);
      } else {
        pins.add(q);
        face(entry.key, q, 11 * follow);
      }
    }
    final q = active[chosen]!;
    final k = follow * (.85 + .15 * math.sin(math.pi * (slot % 1)));
    final top = Offset(q.dx.clamp(60.0, 300.0), q.dy - 41 * k);
    c.drawLine(
      q,
      top,
      Paint()
        ..color = _copper
        ..strokeWidth = 1.5,
    );
    dot(q, _copper, 3);
    face(chosen, top, 17 * k, rim: _copper);
    final label = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: top - const Offset(0, 32),
        width: 110,
        height: 21,
      ),
      const Radius.circular(12),
    );
    c.drawRRect(label, Paint()..color = const Color(0xdf06121b));
    text(
      film.credits[chosen],
      top.dy - 38,
      10.5,
      x: top.dx - 50,
      width: 100,
      center: true,
    );
  }
}
