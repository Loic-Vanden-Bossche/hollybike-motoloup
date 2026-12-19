import 'dart:math' as math;

import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'solo_plan.dart';

String soloDuration(int seconds) {
  final hours = seconds ~/ 3600, minutes = seconds ~/ 60 % 60;
  if (hours == 0) return '$minutes min ${seconds % 60} s';
  return '$hours h ${minutes.toString().padLeft(2, '0')} min';
}

class SoloTrace extends StatelessWidget {
  final List<Point> path, recorded;
  final List<int> breaks;
  final String title;
  const SoloTrace({
    super.key,
    required this.path,
    required this.recorded,
    required this.title,
    this.breaks = const [],
  });

  Future<void> _map(BuildContext context, List<Point> track) async {
    final lines = sections(track, track == recorded ? breaks : const []);
    if (lines.isEmpty) return;
    final index = lines.length == 1
        ? 0
        : await showModalBottomSheet<int>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            builder: (sheet) => ListView.builder(
              shrinkWrap: true,
              itemCount: lines.length,
              itemBuilder: (_, i) => ListTile(
                leading: const Icon(Icons.route_outlined),
                title: Text('Tronçon ${i + 1} sur ${lines.length}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(sheet).pop(i),
              ),
            ),
          );
    if (!context.mounted || index == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
            child: RideMap(
              fileUrl: null,
              localGeoJson: geometry(lines[index]),
              title: title,
              onReady: () {},
              onFallback: () {},
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final track = recorded.length >= 2 ? recorded : path;
    final c = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: track.length < 2
          ? HomeLandscape(now: DateTime.now(), sky: Sky.clear)
          : Material(
              color: c.primaryContainer,
              child: InkWell(
                onTap: () => _map(context, track),
                child: Stack(
                  children: [
                    RepaintBoundary(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 820),
                        curve: Curves.easeOutCubic,
                        builder: (_, value, _) => CustomPaint(
                          size: const Size(double.infinity, 208),
                          painter: _TracePainter(
                            c,
                            path,
                            recorded,
                            breaks,
                            value,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      top: 10,
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: c.surface,
                        foregroundColor: c.secondary,
                        child: const Icon(
                          Icons.open_in_full_rounded,
                          size: 17,
                          semanticLabel: 'Ouvrir la carte',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _TracePainter extends CustomPainter {
  final ColorScheme c;
  final List<Point> plan, points;
  final List<int> breaks;
  final double t;
  final int count;
  _TracePainter(this.c, this.plan, this.points, this.breaks, this.t)
    : count = points.length;
  @override
  bool shouldRepaint(_TracePainter old) =>
      old.c != c ||
      old.plan != plan ||
      old.points != points ||
      old.t != t ||
      old.count != count;
  @override
  void paint(Canvas canvas, Size size) {
    final all = [...plan, ...points];
    if (all.length < 2) return;
    final w = size.width, h = size.height;
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = c.secondary.withValues(alpha: .09);
    for (double y = -48; y < h + 70; y += 10) {
      canvas.drawPath(
        Path()
          ..moveTo(0, y)
          ..cubicTo(w * .48, y + 60, w * .55, y - 72, w, y - 15),
        ink,
      );
    }
    final k = math.cos(all.first[1] * math.pi / 180);
    var left = all.first[0], right = left, low = all.first[1], high = low;
    for (final p in all) {
      left = math.min(left, p[0]);
      right = math.max(right, p[0]);
      low = math.min(low, p[1]);
      high = math.max(high, p[1]);
    }
    final scale = math.min(
      (w - 82) / math.max(.0001, (right - left) * k),
      (h - 48) / math.max(.0001, high - low),
    );
    Offset project(Point p) => Offset(
      w * .48 + (p[0] - (left + right) / 2) * scale * k,
      h / 2 - (p[1] - (low + high) / 2) * scale,
    );
    void draw(List<Point> path, Color color, double width) {
      if (path.length < 2) return;
      final route = Path();
      final stride = math.max(1, path.length ~/ 2400);
      final end = ((path.length - 1) * t).round();
      for (int i = 0; i <= end; i++) {
        final move = i == 0 || path == points && breaks.contains(i);
        if (!move && i % stride != 0 && i != end) continue;
        final p = project(path[i]);
        if (move) {
          route.moveTo(p.dx, p.dy);
        } else {
          route.lineTo(p.dx, p.dy);
        }
      }
      ink
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width + 4
        ..color = c.surface.withValues(alpha: .8);
      canvas.drawPath(route, ink);
      canvas.drawPath(
        route,
        ink
          ..strokeWidth = width
          ..color = color,
      );
    }

    draw(
      plan,
      points.isEmpty ? c.secondary : c.onPrimary.withValues(alpha: .45),
      3,
    );
    draw(points, c.secondary, 3.8);
    final route = points.isEmpty ? plan : points;
    final end = project(route.last);
    canvas.drawCircle(project(route.first), 6, Paint()..color = c.secondary);
    canvas.drawCircle(end, 12, Paint()..color = c.copper.withValues(alpha: .3));
    canvas.drawCircle(end, 7, Paint()..color = c.surface);
    canvas.drawCircle(end, 5, Paint()..color = c.copper);
  }
}
