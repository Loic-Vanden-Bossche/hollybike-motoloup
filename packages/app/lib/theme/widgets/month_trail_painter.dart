import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A moving window on a looping road. The position is a function of scroll
/// distance, not time, so flinging back retraces exactly the same bends.
class MonthTrailPainter extends CustomPainter {
  MonthTrailPainter({
    required this.scheme,
    required this.month,
    required this.nextMonth,
    required this.nextStart,
    required this.reduced,
    required this.distance,
    required this.reveal,
  }) : super(repaint: reduced ? null : Listenable.merge([reveal, distance]));

  final ColorScheme scheme;
  final int month;
  final int? nextMonth;
  final double nextStart;
  final bool reduced;
  double get _travel => reduced ? month * 100.0 : distance.value;

  // Blend only the scenery. The road and marker keep a single scroll clock.
  double get blend {
    if (reduced || nextMonth == null) return 0;
    final t = (1 - (nextStart - distance.value) / 112).clamp(0.0, 1.0);
    return Curves.easeInOut.transform(t);
  }

  final ValueListenable<double> distance;
  final Animation<double> reveal;

  static const _frame = Rect.fromLTWH(0, 0, 540, 190);
  static const _period = 960.0;
  // Both ends have the same height and tangent. Keep the path metrics out of
  // the scroll loop, including when a turn straddles the edge of a tile.
  static final _road = Path()
    ..moveTo(0, 146)
    ..cubicTo(64, 146, 202, 164, 196, 123)
    ..cubicTo(193, 93, 113, 120, 130, 89)
    ..cubicTo(148, 57, 284, 139, 324, 99)
    ..cubicTo(352, 71, 250, 71, 284, 44)
    ..cubicTo(318, 17, 410, 74, 470, 55)
    ..cubicTo(535, 35, 622, 9, 630, 53)
    ..cubicTo(636, 85, 544, 64, 560, 92)
    ..cubicTo(582, 130, 712, 43, 762, 76)
    ..cubicTo(798, 100, 689, 103, 724, 134)
    ..cubicTo(754, 161, 904, 70, 900, 110)
    ..cubicTo(895, 140, 815, 123, 837, 147)
    ..cubicTo(855, 166, 908, 146, _period, 146);
  static final _metric = _road.computeMetrics().single;

  static final _edgeFade = const LinearGradient(
    colors: [
      Colors.transparent,
      Colors.white,
      Colors.white,
      Colors.transparent,
    ],
    stops: [0, .14, .88, 1],
  ).createShader(_frame);

  static final _peaks = Path()
    ..moveTo(0, 144)
    ..lineTo(102, 57)
    ..lineTo(156, 100)
    ..lineTo(258, 15)
    ..lineTo(364, 109)
    ..lineTo(420, 73)
    ..lineTo(540, 144)
    ..lineTo(540, 190)
    ..lineTo(0, 190)
    ..close();
  static final _snow = Path()
    ..moveTo(210, 55)
    ..lineTo(258, 15)
    ..lineTo(316, 66)
    ..lineTo(270, 44)
    ..lineTo(254, 53)
    ..lineTo(242, 41)
    ..close();
  static final _hills = Path()
    ..moveTo(0, 126)
    ..cubicTo(130, 126, 158, 34, 274, 102)
    ..cubicTo(388, 169, 430, 126, 540, 126)
    ..lineTo(540, 190)
    ..lineTo(0, 190)
    ..close();
  static final _pine = Path()
    ..moveTo(0, -66)
    ..lineTo(-18, -28)
    ..lineTo(-9, -28)
    ..lineTo(-25, 0)
    ..lineTo(25, 0)
    ..lineTo(9, -28)
    ..lineTo(18, -28)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / _frame.width, size.height / _frame.height);
    canvas.clipRect(_frame);
    // Keep the mask local to the illustration, never the text or glass bar.
    canvas.saveLayer(_frame, Paint());
    final mix = blend;
    _landscape(canvas, month, 1 - mix);
    if (mix > 0) _landscape(canvas, nextMonth!, mix);
    _route(canvas, math.max(7, 1.45 * _frame.width / size.width));
    canvas.drawRect(
      _frame,
      Paint()
        ..shader = _edgeFade
        ..blendMode = BlendMode.dstIn,
    );
    canvas.restore();
    canvas.restore();
  }

  static final _moon = Path.combine(
    PathOperation.difference,
    Path()..addOval(Rect.fromCircle(center: const Offset(153, 38), radius: 21)),
    Path()..addOval(Rect.fromCircle(center: const Offset(162, 30), radius: 18)),
  );

  void _landscape(Canvas canvas, int month, double opacity) {
    if (opacity == 0) return;
    final winter = month == 12 || month <= 2;
    final summer = month >= 6 && month <= 8;
    final autumn = month >= 9 && month <= 11;
    final accent = scheme.isClub
        ? Color.lerp(scheme.secondary, scheme.copper, (month - 1) / 11)!
        : switch (month) {
            1 => scheme.scheduled,
            2 => const Color(0xff84cedd),
            3 => scheme.secondary,
            4 => const Color(0xffdc899f),
            5 => const Color(0xff81bf71),
            6 => const Color(0xffd3be54),
            7 => const Color(0xffe6a133),
            8 => const Color(0xffed8351),
            9 => scheme.copper,
            10 => const Color(0xffc96346),
            11 => scheme.gallery,
            _ => const Color(0xffa3ccdd),
          };
    // Distant ridges move more slowly than the trees and the road.
    final offset = month * 157.0;
    final ridge = (offset + _travel * .16) % _frame.width;
    final trees = (offset + _travel * .39) % _frame.width;
    final paint = Paint();
    final sky = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        accent.withValues(alpha: opacity * .36),
        accent.withValues(alpha: 0),
      ],
    ).createShader(_frame);
    final ground = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        scheme.secondary.withValues(alpha: opacity * .24),
        scheme.secondary.withValues(alpha: 0),
      ],
    ).createShader(const Rect.fromLTWH(0, 65, 540, 125));

    if (month == 12 || month == 1) {
      // Snow in December, a starry sky in January.
      paint.color = scheme.onPrimary.withValues(alpha: opacity * .43);
      for (var i = 0; i < 10; i++) {
        final x = (i * 197 - _travel * .25) % _frame.width;
        final y = (i * 47 + (month == 12 ? _travel * .14 : 0.0)) % 135;
        canvas.drawCircle(Offset(x, y), i.isEven ? 3 : 4, paint);
      }
    }

    for (final dx in [0.0, _frame.width]) {
      canvas.save();
      canvas.translate(dx - ridge, 0);
      if (month == 1) {
        canvas.drawPath(
          _moon,
          paint..color = accent.withValues(alpha: opacity * .62),
        );
      } else if (summer || autumn || month == 2) {
        canvas.drawCircle(
          Offset(155, switch (month) {
            7 => 37,
            8 || 10 => 69,
            _ => 54,
          }),
          summer ? 29 : 21,
          paint..color = scheme.copper.withValues(alpha: opacity * .58),
        );
      }
      canvas.drawPath(winter || autumn ? _peaks : _hills, paint..shader = sky);
      paint.shader = null;
      if (winter) {
        canvas.drawPath(
          _snow,
          paint..color = scheme.onPrimary.withValues(alpha: opacity * .48),
        );
      }
      canvas.restore();

      canvas.save();
      canvas.translate(dx - trees, 0);
      canvas.drawPath(_hills, paint..shader = ground);
      paint.shader = null;
      for (final (x, y, scale) in [
        (56.0, 134.0, .7),
        (101.0, 126.0, 1.0),
        (390.0, 162.0, .8),
      ]) {
        canvas.save();
        canvas.translate(x, y);
        canvas.scale(scale);
        paint.color = scheme.secondary.withValues(alpha: opacity * .36);
        if (winter || summer) {
          canvas.drawPath(_pine, paint);
        } else {
          canvas.drawRect(const Rect.fromLTWH(-3, -36, 6, 40), paint);
          canvas.drawCircle(
            const Offset(0, -40),
            24,
            paint
              ..color = (month == 4 ? scheme.copper : accent).withValues(
                alpha: opacity * .46,
              ),
          );
        }
        canvas.restore();
      }
      canvas.restore();
    }
  }

  void _route(Canvas canvas, double stroke) {
    final progress = Curves.easeOutCubic.transform(reveal.value);
    final travel = _travel * .86;
    final cursor = (travel + 416 * progress) % _period;
    final length = cursor / _period * _metric.length;
    final point = _metric.getTangentForOffset(length)!.position;
    // Follow some of the lateral motion, leaving the marker free to turn.
    final camera = cursor + (point.dx - cursor) * .35 - 416 * progress;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final ink = scheme.secondary;
    for (final dx in [-_period, 0.0, _period]) {
      final left = dx - camera;
      if (left > _frame.width || left + _period < 0) continue;
      canvas.save();
      canvas.translate(left, 0);
      canvas.drawPath(
        _road,
        line
          ..strokeWidth = stroke * .6
          ..color = ink.withValues(alpha: .30),
      );
      if (dx <= 0) {
        canvas.drawPath(
          dx < 0 ? _road : _metric.extractPath(0, length),
          line
            ..strokeWidth = stroke
            ..color = ink,
        );
      }
      canvas.restore();
    }
    final marker = point.translate(-camera, 0);
    final paint = Paint();
    canvas.drawCircle(
      marker,
      stroke * 3,
      paint..color = scheme.copper.withValues(alpha: .23),
    );
    canvas.drawCircle(marker, stroke * 1.9, paint..color = scheme.primary);
    canvas.drawCircle(marker, stroke * 1.45, paint..color = scheme.copper);
  }

  @override
  bool shouldRepaint(MonthTrailPainter oldDelegate) =>
      oldDelegate.distance != distance ||
      oldDelegate.month != month ||
      oldDelegate.nextMonth != nextMonth ||
      oldDelegate.nextStart != nextStart ||
      oldDelegate.reduced != reduced ||
      oldDelegate.scheme != scheme ||
      oldDelegate.reveal != reveal;
}
