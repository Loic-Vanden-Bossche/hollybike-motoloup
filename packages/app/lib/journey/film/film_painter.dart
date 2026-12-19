import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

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

  void draw() {
    c.drawRect(_page, Paint()..color = _ink);
    final intro = 1 - _ease((t - 4) / .95);
    final end = _ease((t - film.recap + .5) / .9);
    final credits = _ease((t - film.recap - RideFilm.figures + .5) / .9);
    final shot = moment.shot;
    if (!path.empty) {
      map(intro, end);
    } else {
      wash([const Color(0xff0a3e41), _ink], [0, 1]);
      if (film.shots.isNotEmpty) {
        fade(.48, () => photo(film.shots.first.image, _page, t / film.seconds));
      }
    }
    wash(
      [
        _ink.withValues(alpha: .92),
        _ink.withValues(alpha: .06),
        _ink.withValues(alpha: .04),
        _ink,
      ],
      [0, .28, .56, 1],
    );
    if (intro > 0) {
      fade(intro, () {
        wash(
          [_ink.withValues(alpha: 0), _ink.withValues(alpha: .96)],
          [.42, .88],
        );
        c.save();
        c.translate(0, 18 * (1 - _ease(t / 1.35)) - 12 * (1 - intro));
        text(film.date.toUpperCase(), 373, 12, color: _mint, spacing: 2.3);
        text(
          film.title,
          402,
          film.title.length > 85
              ? 21
              : film.title.length > 42
              ? 25
              : 34,
          lines: film.title.length > 85 ? 7 : 5,
          weight: 825,
          spacing: -1,
        );
        c.restore();
      });
    }
    fade((1 - intro) * (1 - end), () {
      if (shot != null) {
        final phase = moment.phase;
        fade(_ease(phase * 6) * _ease((1 - phase) * 6), () {
          final item = film.shots[shot];
          c.drawRect(_page, Paint()..color = _ink.withValues(alpha: .6));
          final ratio = item.image.width / item.image.height;
          final height = (318 / ratio).clamp(207.0, 372.0);
          final box = Rect.fromCenter(
            center: Offset(180, 326 + 16 * (1 - _ease(phase * 5))),
            width: 318,
            height: height,
          );
          final edge = RRect.fromRectAndRadius(box, const Radius.circular(15));
          c.save();
          c.clipRRect(edge);
          photo(item.image, box, phase);
          c.restore();
          c.drawRRect(
            edge,
            Paint()
              ..color = _white.withValues(alpha: .5)
              ..style = PaintingStyle.stroke
              ..strokeWidth = .9,
          );
          text(
            'PHOTO  ${shot + 1}  /  ${film.shots.length}',
            box.bottom + 16,
            11,
            spacing: 2,
            color: _white,
            center: true,
          );
        });
      }
      if (!path.empty) {
        final located = shot == null || film.shots[shot].stop != null;
        final label = !located
            ? 'SOUVENIRS'
            : path.legs.isEmpty
            ? 'LE GROUPE'
            : path.legs.length == 1
            ? 'SUR LA ROUTE'
            : 'ÉTAPE  ${path.cursor(p).$1 + 1}  /  ${path.legs.length}';
        text(label, 83, 11, spacing: 2.1, color: _mint);
        if (located && path.legs.isNotEmpty) {
          text(
            '${(p * path.length / 1000).toStringAsFixed(1).replaceFirst('.', ',')} km',
            101,
            26,
            weight: 800,
          );
        }
        final bar = Paint()
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        c.drawLine(
          const Offset(27, 572),
          const Offset(333, 572),
          bar..color = const Color(0xff425560),
        );
        c.drawLine(
          const Offset(27, 572),
          Offset(27 + 306 * p, 572),
          bar..color = _mint,
        );
        c.drawCircle(Offset(27 + 306 * p, 572), 3.7, Paint()..color = _mint);
      }
    });
    if (end > 0) {
      c.drawRect(_page, Paint()..color = _ink.withValues(alpha: .72 * end));
      fade(end * (1 - credits), stats);
      fade(credits, roll);
    }
    wordmark();
    if (film.terrain != null) {
      text('Relief © Mapzen', 599, 9, color: _fog, weight: 500, center: true);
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
    text('Merci à tous', 137, 33, center: true, weight: 840, spacing: -1);
    text(
      'SUR LA ROUTE ENSEMBLE',
      188,
      11,
      color: _mint,
      spacing: 2,
      center: true,
    );
    if (names.isEmpty) {
      text('À la prochaine balade', 305, 20, center: true);
    } else {
      final columns = names.length > 9 ? 2 : 1;
      final rows = (names.length / columns).ceil();
      final offset = rows > 8
          ? 242 - (rows - 8) * 34 * phase
          : 363 - rows * 17 - 15 * phase;
      for (final (i, name) in names.indexed) {
        final y = offset + (i ~/ columns) * 34;
        if (y < 216 || y > 500) continue;
        final alpha = _ease((y - 216) / 22) * _ease((500 - y) / 22);
        text(
          name,
          y,
          columns == 1 ? 19 : 15,
          x: 26 + (i % columns) * 154.0,
          width: 308 / columns,
          color: _white.withValues(alpha: alpha),
          center: true,
          weight: 650,
        );
      }
    }
    text('HOLLYBIKE', 545, 13, color: _copper, center: true, spacing: 3);
  }

  void map(double intro, double end) {
    final terrain = film.terrain;
    final angle = -.36 + .64 * _ease(t / film.seconds) + .14 * math.sin(5 * p);
    final a = math.cos(angle);
    final b = math.sin(angle);
    final follow = (1 - intro) * (1 - end);
    final zoom =
        226 + 34 * _ease(t / 4) + (path.legs.isEmpty ? 0 : 378 * follow);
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
        320 - 102 * intro + (y * .70 - (z - base) * .72) * scale,
      );
    }

    if (terrain != null) {
      terrain.draw(c, project);
    } else {
      wash([const Color(0xff0d333c), _ink], [0, 1]);
      final grid = Paint()
        ..color = const Color(0x2244dec5)
        ..strokeWidth = .55;
      for (var i = -20; i <= 20; i++) {
        final v = i / 13;
        c.drawLine(
          project(Offset(v, -1.5), 0),
          project(Offset(v, 1.5), 0),
          grid,
        );
        c.drawLine(
          project(Offset(-1.5, v), 0),
          project(Offset(1.5, v), 0),
          grid,
        );
      }
    }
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
    for (final (i, line) in path.riders.indexed) {
      final rider = path.riderAt(line, p);
      if (rider == null) continue;
      dot(pin(rider), const [_white, Color(0xffc7b9ff), _copper][i % 3], 3.7);
    }
  }
}
