import 'dart:math' as math;

import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/theme/club_finish.dart';
import 'package:material_ui/material_ui.dart';

/// Reuse the agenda's tab animation. Everywhere else the illustration is still.
class ClubHeaderPainter extends CustomPainter {
  ClubHeaderPainter(this.finish, this.accent, this.progress)
    : super(repaint: progress);

  final ClubFinish finish;
  final Color accent;
  final Animation<double>? progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final width = math.min(size.width, 760.0);
    final shift = 17 * math.sin((progress?.value ?? 0) * 2 * math.pi);
    final paint = Paint()
      ..color = accent.withValues(alpha: .17 * finish.intensity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .85;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width - width, 0);
    canvas.scale(width / 390);
    switch (finish.effect) {
      case ClubEffect.chrome:
      case ClubEffect.virage:
      case ClubEffect.dune:
      case ClubEffect.lilas:
        for (double i = 0; i < 16; i++) {
          final path = Path()..moveTo(-2, 148 + i * 1.35);
          switch (finish.effect) {
            case ClubEffect.chrome:
              path.cubicTo(
                170,
                146 - i * 7,
                219 + shift,
                -153 + i * 8,
                411,
                61 + i * 6,
              );
            case ClubEffect.virage:
              path.cubicTo(
                170,
                148 - i * 3,
                120 + shift,
                -77 + i * 7,
                415,
                19 + i * 7,
              );
            case ClubEffect.dune:
              path.cubicTo(
                130,
                -38 + i * 7,
                215 + shift,
                159 + i * 2,
                400,
                -53 + i * 6,
              );
            case ClubEffect.lilas:
              path.cubicTo(
                217,
                51 + i * 3,
                121 + shift,
                -72 + i * 3,
                416,
                46 + i * 9,
              );
            default:
              break;
          }
          canvas.drawPath(path, paint);
        }
      case ClubEffect.grenat:
        canvas.translate(300 + shift, 100);
        canvas.rotate(-.54);
        for (double i = 0; i < 13; i++) {
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: 114 + i * 22,
              height: 84 + i * 12,
            ),
            paint,
          );
        }
      case ClubEffect.glacier:
        paint
          ..style = PaintingStyle.fill
          ..color = accent.withValues(alpha: .08 * finish.intensity);
        for (double i = 0; i < 12; i++) {
          final x = 188 + i * 22;
          canvas.drawPath(
            Path()
              ..moveTo(x, -10)
              ..lineTo(x - 83 + shift, 123)
              ..lineTo(x - 29, (i * 39) % 87)
              ..close(),
            paint,
          );
        }
      case ClubEffect.foret:
        paint
          ..style = PaintingStyle.fill
          ..color = accent.withValues(alpha: .11 * finish.intensity);
        final leaf = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(12, -18, 46, -4)
          ..quadraticBezierTo(26, 19, 0, 0);
        for (double i = 0; i < 15; i++) {
          canvas.save();
          canvas.translate(166 + (i * 89) % 215, (i * 27) % 60);
          canvas.rotate((i * .6) % 2 + shift * .012);
          canvas.drawPath(leaf, paint);
          canvas.restore();
        }
      case ClubEffect.rallye:
        paint
          ..style = PaintingStyle.fill
          ..color = accent.withValues(alpha: .11 * finish.intensity);
        canvas.translate(190 + shift, 0);
        canvas.skew(-.4, 0);
        for (var i = 0; i < 60; i++) {
          if ((i + i ~/ 12).isEven) {
            canvas.drawRect(
              Rect.fromLTWH(i % 12 * 19.0, i ~/ 12 * 19.0, 19, 19),
              paint,
            );
          }
        }
      case ClubEffect.none:
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ClubHeaderPainter old) =>
      finish != old.finish || accent != old.accent || progress != old.progress;
}
