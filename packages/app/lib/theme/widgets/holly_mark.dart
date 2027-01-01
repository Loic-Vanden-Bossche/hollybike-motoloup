import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The same artwork is used for the launcher, the splash and the in-app mark.
class HollyMark extends StatelessWidget {
  final double size;
  const HollyMark({super.key, this.size = 54});

  @override
  Widget build(BuildContext context) {
    return ClubIllustration(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 1250),
          builder: (_, progress, _) => CustomPaint(
            size: Size.square(size),
            painter: HollyMarkPainter(progress: progress),
          ),
        ),
      ),
    );
  }
}

class HollyMarkPainter extends CustomPainter {
  final double progress;
  final bool background;

  const HollyMarkPainter({this.progress = 1, this.background = true});

  static final _ridge = Path()
    ..moveTo(5, 43)
    ..lineTo(23, 13)
    ..quadraticBezierTo(24.5, 10.5, 26, 13)
    ..lineTo(36, 28.5)
    ..lineTo(40, 23)
    ..quadraticBezierTo(41.5, 21, 43, 23)
    ..lineTo(59, 43)
    ..lineTo(5, 43)
    ..close();
  static final _snow = Path()
    ..moveTo(5, 43)
    ..lineTo(23, 13)
    ..quadraticBezierTo(24.5, 10.5, 26, 13)
    ..lineTo(32.5, 23)
    ..lineTo(24, 19.5)
    ..lineTo(13, 43)
    ..close();
  // The two edges meet at the summit. Following them separately gives the
  // switchback a taper without changing the stroke width of the whole path.
  static final _left =
      (Path()
            ..moveTo(14, 53)
            ..cubicTo(16, 43, 42, 44, 37, 40)
            ..cubicTo(34, 37, 19, 38, 22, 32)
            ..quadraticBezierTo(24, 28.5, 32, 27.5))
          .computeMetrics()
          .single;
  static final _right =
      (Path()
            ..moveTo(32, 27.5)
            ..cubicTo(16, 34, 33, 33, 40, 36)
            ..cubicTo(57, 43, 27, 47, 28, 53))
          .computeMetrics()
          .single;

  @override
  void paint(Canvas canvas, Size size) {
    const bounds = Rect.fromLTWH(0, 0, 64, 64);
    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    if (background) {
      final tile = RRect.fromRectAndRadius(bounds, const Radius.circular(18));
      canvas.drawRRect(
        tile,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff104650), Color(0xff09212d)],
          ).createShader(bounds),
      );
      canvas.drawRRect(
        tile.deflate(.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0x3555e1c3),
      );
    }

    final sunrise = const Interval(
      .16,
      .86,
      curve: Curves.easeOutCubic,
    ).transform(progress);
    canvas.drawCircle(
      Offset(43, 30 - 16 * sunrise),
      6,
      Paint()..color = const Color(0xffff994f),
    );
    final rise = const Interval(
      0,
      .54,
      curve: Curves.easeOutCubic,
    ).transform(progress);
    canvas.translate(0, 4 * (1 - rise));
    canvas.drawPath(
      _ridge,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff83ffe0), Color(0xff16b9a2)],
        ).createShader(bounds),
    );
    canvas.drawPath(_snow, Paint()..color = const Color(0xffeffffc));

    // The line grows from the foreground to the pass, narrowing as it climbs.
    final trace = const Interval(
      .18,
      1,
      curve: Curves.easeInOutCubic,
    ).transform(progress);
    if (trace > 0) {
      final road = _left.extractPath(0, _left.length * trace)
        ..extendWithPath(
          _right.extractPath(_right.length * (1 - trace), _right.length),
          Offset.zero,
        )
        ..close();
      canvas.drawPath(
        road,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3.5
          ..color = const Color(0xff092530),
      );
      canvas.drawPath(road, Paint()..color = const Color(0xfff1fffb));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(HollyMarkPainter oldDelegate) =>
      progress != oldDelegate.progress || background != oldDelegate.background;
}
