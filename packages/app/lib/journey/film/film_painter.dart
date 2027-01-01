import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

import '../../theme/holly_theme.dart';
import '../../theme/widgets/holly_mark.dart';
import 'film_path.dart';
import 'film_streets.dart';
import 'ride_film.dart';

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
  late final _day = film.palette?.day;
  late final _night = film.palette?.night;
  late final _mapFilter = _day?.illustrationFilter;
  Color get _ink => _night?.surface ?? const Color(0xff06121b);
  Color get _white => _night?.onPrimary ?? const Color(0xfff3faf9);
  Color get _fog => _night?.onPrimaryContainer ?? const Color(0xffb3cbd2);
  Color get _mint => _night?.secondary ?? const Color(0xff63ffdc);
  Color get _copper => _night?.copper ?? const Color(0xffff9a5c);

  void text(
    String s,
    double y,
    double size, {
    double x = 26,
    double width = 308,
    Color? color,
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
          color: color ?? _white,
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
    final brand = film.brand;
    if (brand != null) {
      final logo = brand.logo;
      if (logo != null) {
        final size = Size(logo.width.toDouble(), logo.height.toDouble());
        final scale = 36 / size.longestSide;
        c.drawImageRect(
          logo,
          Offset.zero & size,
          Rect.fromCenter(
            center: const Offset(41, 49),
            width: size.width * scale,
            height: size.height * scale,
          ),
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
      final x = logo == null ? 26.0 : 65.0;
      text(
        brand.name.toUpperCase(),
        42,
        12,
        x: x,
        width: 332 - x,
        spacing: 2.1,
        weight: 850,
      );
      return;
    }
    c.save();
    c.translate(23, 31);
    final filter = _night?.illustrationFilter;
    if (filter != null) {
      c.saveLayer(
        const Rect.fromLTWH(0, 0, 36, 36),
        Paint()..colorFilter = filter,
      );
    }
    HollyMarkPainter(
      progress: _ease(t / .95),
      background: false,
    ).paint(c, const Size.square(36));
    if (filter != null) c.restore();
    c.restore();
    text('HOLLYBIKE', 42, 12, x: 65, width: 190, spacing: 2.1, weight: 850);
  }

  late final String group =
      '${film.participants} participant${film.participants == 1 ? '' : 's'}';

  void face(int i, Offset center, double radius, {Color? rim}) {
    final image = i < film.avatars.length ? film.avatars[i] : null;
    final box = Rect.fromCircle(center: center, radius: radius);
    c.drawCircle(center, radius + 2, Paint()..color = _ink);
    c.drawCircle(center, radius + 1, Paint()..color = rim ?? _mint);
    if (image != null) {
      c.save();
      c.clipPath(Path()..addOval(box));
      photo(image, box, 0);
      c.restore();
    } else {
      c.drawCircle(
        center,
        radius,
        Paint()..color = _night?.primaryContainer ?? const Color(0xff10353d),
      );
      text(
        film.credits[i].trim().characters.take(1).toString().toUpperCase(),
        center.dy - radius * .55,
        radius,
        x: box.left,
        width: radius * 2,
        center: true,
        color: rim ?? _mint,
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
    final cover = film.cover;
    final opacity = cover == null ? 0.0 : 1 - _ease((t - 2.45) / 1.95);
    Offset? anchor;
    if (opacity < 1) {
      if (path.empty) {
        contours();
      } else {
        anchor = map(
          intro,
          end,
          shot == null ? null : film.shots[shot].pin?.local,
          mix,
        );
      }
    }
    if (cover != null && opacity > 0) {
      fade(opacity, () => photo(cover, _page, t / 4));
    }
    wash(
      [
        for (final a in [0xf3, 0xb6, 0x08, 0x04, 0xa8, 0xf9]) _ink.withAlpha(a),
      ],
      [0, .19, .34, .64, .83, 1],
    );
    if (intro > 0) {
      fade(intro, () {
        wash([_ink.withAlpha(0), _ink.withAlpha(0xf0)], [.32, .85]);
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
      if (!path.empty) {
        dashboard();
      } else if (film.shots.isNotEmpty) {
        text(film.date.toUpperCase(), 91, 10, spacing: 2, color: _mint);
        text(film.title, 111, 21, lines: 2, weight: 810);
        cast(550);
      }
      if (shot != null && mix > 0) memory(shot, anchor, mix);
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
    if (opacity < 1 && (film.map != null || film.terrain != null)) {
      final sources = [
        if (film.map != null) 'OpenFreeMap · © OpenMapTiles · © OpenStreetMap',
        if (film.terrain != null) 'Mapzen',
      ];
      text(sources.join(' · '), 607, 9, color: _fog, weight: 500, center: true);
    }
  }

  // The tail ends at the same projected location as the route. An album
  // photo without a reliable position has neither a tail nor a map marker.
  void memory(int i, Offset? anchor, double mix) {
    final item = film.shots[i];
    final ratio = item.image.width / item.image.height;
    final width = (136 * ratio).clamp(112.0, 176.0);
    final height = (width / ratio).clamp(88.0, 136.0);
    final x = (anchor?.dx ?? 180).clamp(width / 2 + 16, 344 - width / 2);
    final bottom = anchor == null
        ? (path.empty ? 320 : 245) + (height + 32) / 2
        : (anchor.dy - 22).clamp(200 + height, 477.0);
    final bounds = Rect.fromLTWH(
      x - width / 2,
      bottom - height - 32,
      width,
      height + 32,
    );
    final frame = RRect.fromRectAndRadius(bounds, const Radius.circular(15));
    final shape = Path()..addRRect(frame);
    final owner = item.owner;

    c.save();
    // Restrict the animated layer to the bubble, even for the HD export.
    if (mix < 1) {
      c.saveLayer(
        bounds.inflate(26),
        Paint()..color = _white.withValues(alpha: mix),
      );
    }
    c.translate(0, 8 * (1 - mix));
    c.drawShadow(
      shape,
      _night?.surface.withAlpha(0xf0) ?? const Color(0xf000080d),
      8,
      false,
    );
    if (anchor != null) {
      final tip = (anchor.dx - x).clamp(22 - width / 2, width / 2 - 22) + x;
      final pointer = Path()
        ..moveTo(tip - 10, bottom - 2)
        ..lineTo(tip, bottom + 10)
        ..lineTo(tip + 10, bottom - 2)
        ..close();
      c.drawPath(pointer, Paint()..color = _white);
    }
    c.drawRRect(frame, Paint()..color = _white);
    final imageRect = Rect.fromLTWH(
      bounds.left + 3,
      bounds.top + 3,
      width - 6,
      height,
    );
    c.save();
    c.clipRRect(
      RRect.fromRectAndCorners(
        imageRect,
        topLeft: const Radius.circular(12),
        topRight: const Radius.circular(12),
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      ),
    );
    photo(item.image, imageRect, .65 * _ease(moment.phase));
    c.restore();
    final known = owner != null && owner >= 0 && owner < film.credits.length;
    if (known) {
      face(owner, Offset(bounds.left + 16, bottom - 15), 8);
    }
    final inset = known ? 31.0 : 10.0;
    text(
      known ? film.credits[owner] : film.date,
      bottom - 21.5,
      11.5,
      x: bounds.left + inset,
      width: width - inset - 8,
      color: _ink,
      weight: 780,
    );
    if (mix < 1) c.restore();
    c.restore();
    text(
      '${anchor == null ? 'ALBUM' : 'PHOTO'}   ${i + 1} / ${film.shots.length}',
      42,
      10,
      x: 222,
      width: 120,
      color: _mint.withValues(alpha: mix),
      spacing: 1.2,
      center: true,
    );
  }

  String get km =>
      '${(p * path.length / 1000).toStringAsFixed(1).replaceFirst('.', ',')} km';

  void dashboard() {
    if (path.legs.isNotEmpty) {
      final index = path.cursor(p).$1;
      text(
        film.departure > 0 && p < film.departure
            ? 'DÉPART  ·  VUE RUES'
            : film.arrival > 0 && p > 1 - film.arrival
            ? 'ARRIVÉE  ·  VUE RUES'
            : 'ÉTAPE  ${index + 1}  /  ${path.legs.length}',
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
        bar..color = _night?.outlineVariant ?? const Color(0xff425560),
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
    final signature = film.brand?.tagline;
    text(
      signature != null && signature.isNotEmpty ? signature : 'À LA PROCHAINE',
      549,
      11,
      color: _copper,
      center: true,
      spacing: 2.5,
      lines: 3,
    );
  }

  void contours() {
    wash([_night?.secondaryContainer ?? const Color(0xff0d333c), _ink], [0, 1]);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = _night?.secondary.withAlpha(0x35) ?? const Color(0x2353d7c1)
      ..strokeWidth = .65;
    for (var i = 0; i < 38; i++) {
      final y = 55 + i * 13.0 + 16 * math.sin(i / 6 + t / 4);
      final curve = Path()
        ..moveTo(-20, y)
        ..cubicTo(105, y - 135, 250, y + 100, 390, y - 82);
      c.drawPath(curve, line);
    }
  }

  Offset? map(double intro, double end, Offset? photoPoint, double mix) {
    final arrival = film.arrival > 0 && p >= 1 - film.arrival;
    final departure = film.departure > 0 && p <= film.departure;
    final streetTime = departure
        ? film.timeAt(film.departure) - film.timeAt(p)
        : arrival
        ? film.timeAt(p) - film.timeAt(1 - film.arrival)
        : 0.0;
    final street = _ease(streetTime / .55) * (1 - end);
    Offset? anchor;
    if (street < 1) anchor = panorama(intro, end, photoPoint, mix);
    if (street > 0) {
      final from = departure ? 0.0 : 1 - film.arrival;
      final to = departure ? film.departure : 1.0;
      final course = path.focus(to) - path.focus(from);
      final angle =
          -math.atan2(course.dx, -course.dy) +
          .32 -
          .26 * _ease((p - from) / (to - from));
      final center = path.cameraPose(p, null, street: true).center;
      fade(street, () {
        final project = drawFilmStreets(
          c,
          film.map!.districts[departure ? 0 : 1],
          center,
          path.meters,
          angle,
          filter: _mapFilter,
        );
        final point = overlay(project, 1 - intro, photoPoint, street: true);
        if (street >= .5) anchor = point;
      });
    }
    return anchor;
  }

  Offset? panorama(double intro, double end, Offset? photoPoint, double mix) {
    final terrain = film.terrain;
    // The camera glides on the scale of the stage, never on a rider's
    // bearing. The same pose is computed for seeking and for every MP4 frame.
    final angle = -.48 + .20 * _ease(p) + .011 * (t - RideFilm.opening);
    final a = math.cos(angle);
    final b = math.sin(angle);
    final follow =
        _ease((t - 2.5) / 3.2) * (1 - _ease((t - film.recap + .6) / 2.7));
    final pose = path.cameraPose(p, terrain?.height);
    final travel = follow * pose.follow;
    final zoom =
        212 + 28 * _ease(t / 4) + (850 + 60 * math.sin(p * math.pi)) * travel;
    final focus = pose.center * travel;
    // A planned shot is already on the route. Pulling the camera back to
    // its exact pin would undo the smoothing each time a photo appeared.
    final look = photoPoint != null && path.legs.isEmpty
        ? Offset.lerp(focus, photoPoint, mix)!
        : focus;
    final base = pose.height * travel + intro * .042;
    final pitch = .68 + .46 * travel;
    final sin = math.sin(pitch), cos = math.cos(pitch);
    Offset project(Offset xy, double z) {
      final v = xy - look;
      final x = v.dx * a - v.dy * b;
      final y = v.dy * a + v.dx * b;
      final dz = z - base;
      final depth = 1 - (y * sin + dz * cos) * zoom / 560;
      final scale = zoom / depth.clamp(.22, 6);
      return Offset(
        180 + x * scale,
        333 + 29 * travel - 108 * intro + (y * cos - dz * sin) * scale,
      );
    }

    if (terrain != null) {
      wash(
        [
          _day?.secondary ?? const Color(0xff478fbe),
          _day?.secondaryContainer ?? const Color(0xffc7dce5),
          _day?.tertiaryContainer ?? const Color(0xffffd6a4),
        ],
        [0, .17, .29],
      );
      terrain.draw(c, project, filter: _mapFilter);
    } else {
      contours();
    }
    wash(
      [
        _night?.surface.withAlpha(0xb0) ?? const Color(0xb0081b25),
        _night?.copper.withAlpha(0x49) ?? const Color(0x49ffddac),
        _night?.surface.withAlpha(0) ?? const Color(0x0006131c),
        _night?.surface.withAlpha(0) ?? const Color(0x0006131c),
        _ink,
      ],
      [0, .23, .36, .69, .93],
    );
    Offset pin(Offset local) => project(local, terrain?.height(local) ?? 0);
    final roads = film.map?.roads;
    if (roads != null) {
      final major = Path(), minor = Path();
      for (final road in roads) {
        final layer = road.major ? major : minor;
        var start = true;
        for (final point in road.points) {
          final delta = point - look;
          if (delta.distanceSquared > .85 ||
              delta.dy * a + delta.dx * b < -.44) {
            start = true;
            continue;
          }
          final q = pin(point);
          if (start) {
            layer.moveTo(q.dx, q.dy);
          } else {
            layer.lineTo(q.dx, q.dy);
          }
          start = false;
        }
      }
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      c.drawPath(
        minor,
        paint
          ..color =
              _day?.primaryContainer.withAlpha(0x69) ?? const Color(0x69f3efe0)
          ..strokeWidth = .75,
      );
      c.drawPath(
        major,
        paint
          ..color = _day?.onPrimary.withAlpha(0x63) ?? const Color(0x63394d53)
          ..strokeWidth = 2.4,
      );
      c.drawPath(
        major,
        paint
          ..color =
              _day?.tertiaryContainer.withAlpha(0xa6) ?? const Color(0xa6fff6d8)
          ..strokeWidth = 1.35,
      );
    }
    return overlay(pin, follow, photoPoint);
  }

  Offset? overlay(
    Offset Function(Offset) pin,
    double follow,
    Offset? photoPoint, {
    bool street = false,
  }) {
    final route = Path();
    final traveled = Path();
    var distance = 0.0;
    for (final l in path.legs) {
      final target = path.length * p - distance;
      distance += l.last.at;
      if (street && (target < -700 || target > l.last.at + 700)) continue;
      final first = street ? segment(l, target - 700) - 1 : 0;
      final last = street ? segment(l, target + 700) : l.length - 1;
      final start = pin(path.local(l[first].xy));
      route.moveTo(start.dx, start.dy);
      traveled.moveTo(start.dx, start.dy);
      for (var i = first + 1; i <= last; i++) {
        final q = pin(path.local(l[i].xy));
        route.lineTo(q.dx, q.dy);
        if (l[i].at <= target) {
          traveled.lineTo(q.dx, q.dy);
        } else if (l[i - 1].at < target) {
          final tip = pin(path.local(between(l[i - 1], l[i], target)));
          traveled.lineTo(tip.dx, tip.dy);
        }
      }
    }

    if (path.legs.isEmpty) {
      // Draw the actual recorded lines when there was no planned route.
      for (final line in path.riders) {
        for (final (i, sample) in line.indexed) {
          final q = pin(path.local(sample.xy));
          if (i == 0 || sample.at - line[i - 1].at > filmGpsGapMs) {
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
        ..color = _day?.primaryContainer ?? const Color(0xfff6fbf7)
        ..strokeWidth = street ? 9 : 6,
    );
    c.drawPath(
      route,
      brush
        ..color = _day?.secondary ?? const Color(0xff006857)
        ..strokeWidth = street ? 6 : 3.5,
    );
    c.drawPath(
      traveled,
      brush
        ..color = _day?.primary ?? const Color(0xffeff8f6)
        ..strokeWidth = street ? 9 : 6,
    );
    c.drawPath(
      traveled,
      brush
        ..color = _day?.onPrimaryContainer ?? const Color(0xff607d81)
        ..strokeWidth = street ? 6 : 3.5,
    );
    void dot(Offset v, Color color, double r) {
      c.drawCircle(v, r * 2.7, Paint()..color = color.withValues(alpha: .24));
      c.drawCircle(v, r + 2, Paint()..color = _ink);
      c.drawCircle(v, r, Paint()..color = color);
    }

    final head = path.legs.isEmpty ? null : pin(path.focus(p));
    if (head != null && (!street || (1 - p) * path.length < 500)) {
      dot(pin(path.focus(1)), _copper, 4);
    }
    final anchor = photoPoint == null ? null : pin(photoPoint);
    drawRiders(pin, follow, dot, street);
    // Keep the tip legible when the group rides exactly over it.
    if (head != null) {
      final step = street ? math.min(.002, 20 / path.length) : .002;
      final direction =
          pin(path.focus(math.min(1, p + step))) -
          pin(path.focus(math.max(0, p - step)));
      c.save();
      c.translate(head.dx, head.dy);
      c.rotate(math.atan2(direction.dx, -direction.dy));
      c.drawCircle(
        Offset.zero,
        14,
        Paint()
          ..color = _day?.copper.withAlpha(0x44) ?? const Color(0x44be4a16),
      );
      c.drawCircle(Offset.zero, 11, Paint()..color = _white);
      c.drawCircle(
        Offset.zero,
        9.5,
        Paint()..color = _day?.copper ?? const Color(0xffb34513),
      );
      c.drawPath(
        Path()
          ..moveTo(0, -6)
          ..lineTo(5, 5)
          ..lineTo(0, 2.5)
          ..lineTo(-5, 5)
          ..close(),
        Paint()..color = _white,
      );
      c.restore();
    }
    if (anchor != null && (head == null || (head - anchor).distance > 10)) {
      dot(anchor, _copper, 4.5);
    }
    return anchor;
  }

  void drawRiders(
    Offset Function(Offset) pin,
    double follow,
    void Function(Offset, Color, double) dot,
    bool street,
  ) {
    // Keep a stable lane per rider, even when two GPS tracks cross or a
    // recording drops out. Only the portraits move apart, never the fixes.
    final rims = [
      _mint,
      _copper,
      _night?.onSecondaryContainer ?? const Color(0xffa1d9ff),
      _night?.onTertiaryContainer ?? const Color(0xffffd78d),
      _night?.onPrimaryContainer ?? const Color(0xffd5c1ff),
      _night?.onPrimary ?? const Color(0xfff9f8f2),
    ];
    final tags = <({int owner, Offset point, Offset badge, Color rim})>[];
    final count = math.min(rims.length, path.riders.length);
    final seen = <int>{};
    for (final (rank, i) in film.portraitOrder.indexed) {
      final line = path.riders[i];
      final rider = path.riderAt(line, p);
      if (rider == null) continue;
      final q = pin(rider);
      if (!const Rect.fromLTRB(12, 190, 348, 496).contains(q)) continue;
      final owner = i < film.trackOwners.length ? film.trackOwners[i] : null;
      if (owner == null ||
          owner < 0 ||
          owner >= film.credits.length ||
          !seen.add(owner) ||
          tags.length >= count ||
          follow < .1) {
        dot(q, _white, 2.4);
        continue;
      }
      final Offset badge;
      if (street || path.legs.isEmpty) {
        // In a street shot the riders can be several blocks apart. Keep
        // each short leader beside its own fix, clear of the main arrow.
        final positions = [
          for (final dx in [32.0, -32.0, 0.0, 48.0, -48.0])
            for (final dy in [-32.0, 32.0])
              Offset(
                (q.dx + dx).clamp(19.0, 341.0),
                (q.dy + dy).clamp(185.0, 482.0),
              ),
        ];
        final free = positions.where(
          (v) =>
              (v - const Offset(180, 360)).distance > 35 &&
              !tags.any((tag) => (v - tag.badge).distance < 34),
        );
        if (free.isEmpty) {
          dot(q, rims[i % rims.length], 3);
          continue;
        }
        badge = free.first;
      } else {
        final slot = path.riders.length <= count ? rank : tags.length;
        final lane = slot - (count - 1) / 2;
        final left = tags.isEmpty ? 21.0 : tags.last.badge.dx + 33;
        final right = 339.0 - (count - 1 - slot) * 33;
        final x = (q.dx + lane * 32).clamp(left, right);
        final y = (q.dy + 64 - lane.abs() * 12).clamp(370.0, 465.0);
        badge = Offset(x, y);
      }
      tags.add((
        owner: owner,
        point: q,
        badge: badge,
        rim: rims[i % rims.length],
      ));
    }
    for (final tag in tags) {
      c.drawLine(
        tag.point,
        tag.badge,
        Paint()
          ..color = _ink.withValues(alpha: .75 * follow)
          ..strokeWidth = 2.5,
      );
      c.drawLine(
        tag.point,
        tag.badge,
        Paint()
          ..color = tag.rim.withValues(alpha: .95 * follow)
          ..strokeWidth = 1.15,
      );
      dot(tag.point, tag.rim, 3.1);
    }
    for (final tag in tags) {
      face(tag.owner, tag.badge, 14 * follow, rim: tag.rim);
    }
  }
}
