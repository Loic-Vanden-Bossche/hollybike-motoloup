import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/month_trail_painter.dart';
import 'package:material_ui/material_ui.dart';

/// The decorative switchbacks from the web dashboard. Keep separate from GPS data.
class RideTrail extends StatelessWidget {
  final int? month;
  final int? nextMonth;
  final double nextStart;
  final ValueListenable<double>? distance;
  final Animation<double> reveal;

  const RideTrail({super.key})
    : month = null,
      nextMonth = null,
      nextStart = double.infinity,
      distance = null,
      reveal = kAlwaysCompleteAnimation;

  const RideTrail.month({
    super.key,
    required int this.month,
    required this.nextMonth,
    required this.nextStart,
    required ValueListenable<double> this.distance,
    required this.reveal,
  }) : assert(month >= 1 && month <= 12);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (month case final int month) {
      return IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: const Size(540, 190),
            painter: MonthTrailPainter(
              scheme: scheme,
              month: month,
              nextMonth: nextMonth,
              nextStart: nextStart,
              reduced: MediaQuery.disableAnimationsOf(context),
              distance: distance!,
              reveal: reveal,
            ),
          ),
        ),
      );
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 1300),
          curve: Curves.easeOut,
          builder: (_, progress, _) => CustomPaint(
            size: const Size(540, 190),
            painter: _TrailPainter(scheme.secondary, scheme.copper, progress),
          ),
        ),
      ),
    );
  }
}

class _TrailPainter extends CustomPainter {
  const _TrailPainter(this.ink, this.sun, this.progress);
  final Color ink;
  final Color sun;
  final double progress;

  static final _ridge = Path()
    ..moveTo(0, 190)
    ..lineTo(130, 82)
    ..lineTo(176, 115)
    ..lineTo(320, 12)
    ..lineTo(432, 90)
    ..lineTo(540, 35)
    ..lineTo(540, 190)
    ..close();
  static final _foothills = Path()
    ..moveTo(0, 190)
    ..lineTo(207, 117)
    ..lineTo(277, 151)
    ..lineTo(413, 61)
    ..lineTo(540, 129)
    ..lineTo(540, 190)
    ..close();
  static final _road =
      (Path()
            ..moveTo(70, 168)
            ..cubicTo(110, 119, 236, 165, 234, 125)
            ..cubicTo(232, 85, 144, 111, 167, 84)
            ..cubicTo(190, 57, 319, 135, 360, 99)
            ..cubicTo(401, 63, 314, 68, 342, 46)
            ..cubicTo(370, 24, 420, 53, 460, 33))
          .computeMetrics()
          .single;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 540, size.height / 190);
    final paint = Paint();
    for (final (path, alpha) in [(_ridge, .09), (_foothills, .14)]) {
      paint.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          ink.withValues(alpha: alpha),
          ink.withValues(alpha: 0),
        ],
      ).createShader(const Rect.fromLTWH(0, 52, 540, 138));
      canvas.drawPath(path, paint);
    }
    final length = _road.length * progress;
    final point = _road.getTangentForOffset(length)!.position;
    canvas.drawCircle(const Offset(70, 168), 8, Paint()..color = ink);
    canvas.drawPath(
      _road.extractPath(0, length),
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 7,
    );
    canvas.drawCircle(point, 21, Paint()..color = sun.withValues(alpha: .22));
    canvas.drawCircle(point, 11, Paint()..color = sun);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrailPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      ink != oldDelegate.ink ||
      sun != oldDelegate.sun;
}
