part of 'route_preview.dart';

class _PreviewPainter extends CustomPainter {
  final PreviewFrame frame;
  final Map<PreviewTileKey, _Tile> land;
  final bool day;
  final bool dashed;
  final MapPalette? palette;
  _PreviewPainter(
    this.frame,
    this.land,
    this.day,
    this.palette, {
    this.dashed = false,
  });

  bool get small => frame.compact;
  Color get ink =>
      palette?.ink ?? (day ? const Color(0xff143d45) : const Color(0xffe6f4f4));
  Color get paper =>
      palette?.base ??
      (day ? const Color(0xfffafffd) : const Color(0xff0a2432));
  Color get trace =>
      palette?.accent ??
      (day ? const Color(0xff006a5d) : const Color(0xff57f4ce));
  Color get copper =>
      palette?.action ??
      (day ? const Color(0xffb94412) : const Color(0xffff9a55));

  @override
  bool shouldRepaint(_PreviewPainter old) =>
      day != old.day ||
      palette != old.palette ||
      dashed != old.dashed ||
      land != old.land ||
      frame != old.frame;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawColor(
      palette?.base ??
          (day ? const Color(0xffe5eee0) : const Color(0xff172d3a)),
      BlendMode.srcOver,
    );
    final labels = <_Label>[];
    for (final (key, rect) in frame.tiles) {
      final tile = land[key];
      if (tile == null) continue;
      _paintTile(canvas, rect, tile);
      for (final label in tile.labels) {
        final xy = rect.topLeft + label.point * (rect.width / 4096);
        labels.add((point: xy, rank: label.rank, name: label.name));
      }
    }

    if (frame.trace.isNotEmpty || frame.planned.isNotEmpty) {
      if (frame.historyLines.isNotEmpty) {
        final history = Path();
        for (final line in frame.historyLines) {
          history.addPolygon(line, false);
        }
        canvas.drawPath(
          history,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = ink.withValues(alpha: .42),
        );
      }
      _line(canvas, frame.planned, muted: frame.trace.isNotEmpty);
      _line(canvas, frame.trace);
      final active = frame.trace.isEmpty ? frame.planned : frame.trace;
      final start = active.first.first, end = active.last.last;
      if ((end - start).distance > (small ? 10 : 17)) {
        _pin(canvas, start, false);
      }
      _pin(canvas, end, true);
      _labels(canvas, labels, size);
      for (final (number, position) in frame.numbered) {
        final label = _text('$number', 11, bold: true);
        final radius = math.max(10.0, label.width / 2 + 4);
        canvas.drawCircle(position, radius + 2, Paint()..color = copper);
        canvas.drawCircle(position, radius, Paint()..color = paper);
        label.paint(
          canvas,
          position - Offset(label.width / 2, label.height / 2),
        );
        label.dispose();
      }
      if (!small) _footer(canvas, size);
    }
    canvas.restore();
  }

  void _paintTile(Canvas canvas, Rect rect, _Tile tile) {
    canvas.save();
    canvas.clipRect(rect, doAntiAlias: false);
    final k = rect.width / 4096;
    canvas.translate(rect.left, rect.top);
    canvas.scale(k);
    final paint = Paint()
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final paths = tile.paths;
    void layer(_Layer type, Color color, [double width = 0]) {
      final path = paths[type];
      if (path == null) return;
      paint
        ..color = color
        ..style = width == 0 ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = width / k;
      canvas.drawPath(path, paint);
    }

    // Keep major roads below the route's contrast, even with one club color.
    Color tint(Color target, double amount, int light, int dark) =>
        palette == null
        ? Color(day ? light : dark)
        : Color.lerp(paper, target, amount)!;

    layer(_Layer.wood, tint(trace, .21, 0xffb2d8be, 0xff144b45));
    layer(
      _Layer.town,
      palette?.surface ?? Color(day ? 0xfff7f1e4 : 0xff2b404c),
    );
    layer(
      _Layer.river,
      tint(trace, .45, 0xff5eb5c9, 0xff2c7a97),
      small ? .9 : 1.4,
    );
    layer(_Layer.water, tint(trace, .34, 0xff86d0df, 0xff21617b));
    layer(
      _Layer.street,
      tint(ink, .21, 0xfffdfdf6, 0xff47616e),
      small ? .6 : 1,
    );
    layer(
      _Layer.secondary,
      tint(ink, .05, 0xffb0bba9, 0xff102630),
      small ? 1.3 : 2,
    );
    layer(
      _Layer.secondary,
      tint(ink, .32, 0xffffffff, 0xff62808b),
      small ? .8 : 1.3,
    );
    layer(
      _Layer.arterial,
      tint(ink, .05, 0xffd0ad82, 0xff102630),
      small ? 1.6 : 2.8,
    );
    layer(
      _Layer.arterial,
      tint(copper, .57, 0xffffe2ab, 0xffcb946b),
      small ? 1 : 1.9,
    );
    canvas.restore();
  }

  void _line(Canvas canvas, List<List<Offset>> lines, {bool muted = false}) {
    if (lines.isEmpty) return;
    var path = Path();
    for (final line in lines) {
      path.addPolygon(line, false);
    }
    if (muted && dashed) {
      final gaps = Path();
      for (final line in path.computeMetrics()) {
        for (double i = 0; i < line.length; i += 11) {
          gaps.addPath(line.extractPath(i, i + 6), Offset.zero);
        }
      }
      path = gaps;
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final width = small
        ? 2.6
        : muted
        ? 3.2
        : 4.2;
    canvas.drawPath(
      path,
      stroke
        ..color = paper
        ..strokeWidth = width + (small ? 2.2 : 3.6),
    );
    canvas.drawPath(
      path,
      stroke
        ..color = muted
            ? dashed
                  ? copper
                  : ink.withValues(alpha: .56)
            : trace
        ..strokeWidth = width,
    );
    if (small || muted) return;
    // Direction is useful for distinguishing a loop and its reverse.
    stroke
      ..color = paper
      ..strokeWidth = 1.45;
    for (final leg
        in path.computeMetrics().where((p) => p.length > 150).take(4)) {
      for (final fraction in leg.length > 300 ? const [.28, .71] : const [.5]) {
        final t = leg.getTangentForOffset(fraction * leg.length);
        if (t == null) continue;
        final nose = t.position + t.vector * 2,
            base = t.position - t.vector * 1.8;
        final wing = Offset(-t.vector.dy, t.vector.dx) * 2.3;
        canvas.drawLine(base + wing, nose, stroke);
        canvas.drawLine(nose, base - wing, stroke);
      }
    }
  }

  void _pin(Canvas canvas, Offset position, bool arrival) {
    final r = small ? 4.4 : 7.7;
    final p = Paint();
    canvas.drawCircle(position, r + 2, p..color = ink.withValues(alpha: .21));
    canvas.drawCircle(position, r, p..color = arrival ? paper : trace);
    canvas.drawCircle(position, r * .7, p..color = arrival ? copper : paper);
    if (arrival && (!small || palette != null)) {
      final unit = small ? 1.3 : 2.0;
      p.color = paper;
      for (var i = 0; i < 9; i += 2) {
        canvas.drawRect(
          Rect.fromLTWH(
            position.dx + (i % 3 - 1.5) * unit,
            position.dy + (i ~/ 3 - 1.5) * unit,
            unit,
            unit,
          ),
          p,
        );
      }
    }
  }

  TextPainter _text(
    String label,
    double size, {
    double? maxWidth,
    bool bold = false,
    bool halo = false,
  }) => TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
        height: 1.1,
        foreground: halo
            ? (Paint()
                ..color = paper
                ..strokeWidth = 2.8
                ..style = PaintingStyle.stroke
                ..strokeJoin = StrokeJoin.round)
            : (Paint()..color = ink),
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: maxWidth == null ? null : '…',
  )..layout(maxWidth: maxWidth ?? double.infinity);

  void _caption(
    Canvas canvas,
    String label,
    double font,
    Offset center, {
    bool bold = false,
    double? maxWidth,
  }) {
    for (final halo in [true, false]) {
      final t = _text(label, font, maxWidth: maxWidth, bold: bold, halo: halo);
      t.paint(canvas, center - t.size.center(Offset.zero));
      t.dispose();
    }
  }

  void _labels(Canvas canvas, List<_Label> all, Size size) {
    if (all.isEmpty) return;
    final bounds = Offset.zero & size;
    final start =
        (frame.trace.isEmpty ? frame.planned : frame.trace).first.first;
    double score(_Label a) {
      final distance = (a.point - start).distance;
      if (small) return a.rank * 12 + distance;
      return a.rank * 64 +
          math.min(distance, (a.point - bounds.center).distance);
    }

    final visible = all.where((l) => bounds.contains(l.point));
    if (small) {
      _Label? closest;
      var best = double.infinity;
      for (final item in visible) {
        final weight = score(item);
        if (weight < best) {
          best = weight;
          closest = item;
        }
      }
      if (closest != null) {
        _caption(
          canvas,
          closest.name,
          10.5,
          Offset(size.width / 2, 11),
          bold: true,
          maxWidth: math.max(1, size.width - 14),
        );
      }
      return;
    }

    final labels = visible.toList()
      ..sort((a, b) => score(a).compareTo(score(b)));
    final taken = <Rect>[
      Rect.fromLTWH(size.width - 52, 0, 52, 52),
      Rect.fromLTWH(0, size.height - 24, size.width, 24),
      Rect.fromCircle(center: start, radius: 9),
      if (frame.trace.isNotEmpty)
        Rect.fromCircle(center: frame.trace.last.last, radius: 9),
    ];
    // Reject labels over the trace, including between widely spaced samples.
    // The mask costs a few kilobytes for an entire phone-width preview.
    const grid = 5.0;
    final cols = (size.width / grid).ceil();
    final mask = Uint8List(cols * (size.height / grid).ceil());
    for (final line in [...frame.trace, ...frame.planned]) {
      for (var i = 1; i < line.length; i++) {
        final a = line[i - 1], diff = line[i] - a;
        final steps = math.max(1, (diff.distance / 3).ceil());
        for (var j = 0; j <= steps; j++) {
          final p = a + diff * (j / steps);
          if (bounds.contains(p)) {
            mask[(p.dy ~/ grid) * cols + (p.dx ~/ grid)] = 1;
          }
        }
      }
    }
    bool free(Rect r) {
      if (!bounds.contains(r.topLeft) ||
          !bounds.contains(r.bottomRight) ||
          taken.any(r.overlaps)) {
        return false;
      }
      for (var y = r.top ~/ grid; y <= r.bottom ~/ grid; y++) {
        for (var x = r.left ~/ grid; x <= r.right ~/ grid; x++) {
          if (mask[y * cols + x] != 0) return false;
        }
      }
      return true;
    }

    final seen = <String>{};
    var shown = 0;
    for (final item in labels.where((l) => seen.add(l.name)).take(40)) {
      final bold = item.rank < 2;
      final font = bold ? 12.5 : 10.6;
      final t = _text(item.name, font, bold: bold);
      final w = t.width, h = t.height;
      t.dispose();
      final marker = Rect.fromCircle(center: item.point, radius: 3);
      final dot = free(marker);
      // A town centre often lies on the ride. Move its caption to the
      // shoulder of the line, without shifting the actual position dot.
      if (!dot && !bold) continue;
      for (final d in [
        Offset(7 + w / 2, 0),
        Offset(-7 - w / 2, 0),
        Offset(0, -8 - h / 2),
        Offset(0, 8 + h / 2),
        if (bold) ...[
          for (final dx in [-14 - w / 2, 14 + w / 2])
            for (final dy in [0.0, -10.0, 10.0]) Offset(dx, dy),
          for (final dx in [-22 - w / 2, 22 + w / 2])
            for (final dy in [0.0, -13.0, 13.0]) Offset(dx, dy),
        ],
      ]) {
        final center = item.point + d;
        final r = Rect.fromCenter(
          center: center,
          width: w,
          height: h,
        ).inflate(4);
        if (!free(r)) continue;
        taken.add(r.inflate(5));
        if (dot) {
          taken.add(marker);
          canvas.drawCircle(item.point, 3.3, Paint()..color = paper);
          canvas.drawCircle(item.point, 2.1, Paint()..color = ink);
        }
        _caption(canvas, item.name, font, center, bold: bold);
        shown++;
        break;
      }
      if (shown >= 6) break;
    }
  }

  void _footer(Canvas canvas, Size size) {
    final meters = 62 * frame.metersPerPixel;
    final base = math.pow(10, (math.log(meters) / math.ln10).floor());
    final step =
        (meters >= 5 * base
            ? 5
            : meters >= 2 * base
            ? 2
            : 1) *
        base;
    final label = step >= 1000
        ? '${(step / 1000).round()} km'
        : '${step.round()} m';
    final first = Offset(14, size.height - 8);
    final end = first.translate(step / frame.metersPerPixel, 0);
    final path = Path()
      ..moveTo(first.dx, first.dy - 4)
      ..lineTo(first.dx, first.dy)
      ..lineTo(end.dx, end.dy)
      ..lineTo(end.dx, end.dy - 4);
    final bar = Paint()..style = PaintingStyle.stroke;
    canvas.drawPath(
      path,
      bar
        ..strokeWidth = 3.8
        ..color = paper,
    );
    canvas.drawPath(
      path,
      bar
        ..strokeWidth = 1.6
        ..color = ink,
    );
    _caption(
      canvas,
      label,
      10.5,
      Offset((first.dx + end.dx) / 2, first.dy - 8),
    );
    final lat =
        math.atan(math.exp((.5 - frame.origin.dy) * 2 * math.pi)) *
            360 /
            math.pi -
        90;
    final lon = 360 * frame.origin.dx - 180;
    final note = land.isEmpty
        ? 'Départ · ${lat.toStringAsFixed(3)}°, ${lon.toStringAsFixed(3)}°'
        : 'OpenFreeMap · © OpenMapTiles · © OpenStreetMap';
    final text = _text(note, 9.2);
    final gap = size.width - end.dx - 23;
    final scale = (gap / text.width).clamp(.1, 1.0);
    canvas.save();
    canvas.translate(
      size.width - 12 - text.width * scale,
      size.height - 8 - text.height * scale,
    );
    canvas.scale(scale);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & text.size).inflate(3),
        const Radius.circular(4),
      ),
      Paint()..color = paper.withValues(alpha: .88),
    );
    text.paint(canvas, Offset.zero);
    canvas.restore();
    text.dispose();
  }
}
