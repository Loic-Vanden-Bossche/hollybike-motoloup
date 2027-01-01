import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'rider_progress.dart';

final _number = NumberFormat.decimalPattern('fr_FR');
String points(int n) => '${_number.format(n)} XP';
String score(int n, int target) =>
    '${_number.format(n)} / ${_number.format(target)}';

class RiderLevel extends StatelessWidget {
  final RiderProgress progress;
  const RiderLevel({super.key, required this.progress});

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final c = Theme.of(context).colorScheme;
    final large = MediaQuery.textScalerOf(context).scale(14) > 18;
    // The pass is a dark illustration in both modes.
    final night = c.brightness == Brightness.dark;
    final ink = c.isClub
        ? (night ? c.onPrimary : c.primaryContainer)
        : Colors.white;
    final highlight = c.isClub
        ? Color.lerp(c.secondary, ink, .65)!
        : const Color(0xff97f4d0);
    final next = p.nextXp;
    return Material(
      color: c.isClub
          ? (night ? c.surface : c.onPrimary)
          : const Color(0xff063d3c),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: ClubIllustration(
                child: CustomPaint(painter: _MountainPass(night)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.stars_rounded, color: highlight, size: 19),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        p.pending ? 'Calcul du niveau…' : 'Niveau ${p.level}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: highlight,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: ink),
                  ],
                ),
                const SizedBox(height: 4),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: large ? 1 : .68,
                  child: Text(
                    p.pending ? 'Mon parcours' : p.title,
                    style: TextStyle(
                      fontSize: 23,
                      letterSpacing: -.7,
                      fontWeight: FontWeight.w800,
                      color: ink,
                      height: 1.12,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (p.pending)
                  Text(
                    'Repérage des lieux visités',
                    style: TextStyle(color: ink),
                  )
                else ...[
                  DefaultTextStyle(
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(points(p.xp)),
                        Text(
                          next == null
                              ? 'Niveau maximal'
                              : 'Encore ${points(next - p.xp)}',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: p.fraction,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                    color: highlight,
                    backgroundColor: ink.withAlpha(61),
                    semanticsLabel: 'Progression dans le niveau',
                  ),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const ValueKey('rider-levels'),
                onTap: () => showRideSheet<void>(
                  context: context,
                  builder: (_) => _Levels(p),
                ),
                child: Semantics(button: true, label: 'Voir tous les niveaux'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Levels extends StatelessWidget {
  const _Levels(this.progress);
  final RiderProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final p = progress;
    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: .84,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            RideSheetHeader(
              title: 'Les ${RiderProgress.levels.length} niveaux',
              icon: Icons.stacked_line_chart_rounded,
            ),
            const SizedBox(height: 10),
            if (!p.pending)
              Text(
                'Niveau ${p.level} · ${points(p.xp)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: c.secondary,
                ),
              ),
            if (p.nextXp case final target? when !p.pending)
              Text(
                'Encore ${points(target - p.xp)} pour atteindre « ${RiderProgress.levels[p.level].$2} ».',
              ),
            const SizedBox(height: 10),
            const Text(
              'Chaque badge obtenu rapporte une fois ses points d’expérience (XP). Les points sont recalculés à partir du carnet et du garage actuels, balades privées comprises.',
            ),
            const SizedBox(height: 10),
            for (final (i, (floor, title)) in RiderProgress.levels.indexed)
              Builder(
                builder: (_) {
                  final current = !p.pending && i + 1 == p.level;
                  final earned = !p.pending && i + 1 <= p.level;
                  final tone = earned ? c.secondary : c.onPrimaryContainer;
                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: current ? c.secondaryContainer : null,
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      spacing: 12,
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: earned ? c.secondary : c.primary,
                          foregroundColor: earned ? c.onSecondary : tone,
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                            textScaler: TextScaler.noScaling,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: theme.textTheme.titleSmall),
                              Text(
                                points(floor),
                                style: TextStyle(color: tone, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        if (earned)
                          Icon(
                            current ? Icons.stars_rounded : Icons.check_rounded,
                            color: tone,
                            semanticLabel: current
                                ? 'Niveau actuel'
                                : 'Atteint',
                          ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// A small screen-printed pass. Only the sky stretches with the card, so
/// larger accessibility text doesn't distort the road or the mountains.
class _MountainPass extends CustomPainter {
  const _MountainPass(this.night);
  final bool night;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint();
    final deep = night ? const Color(0xff092633) : const Color(0xff033a38);
    canvas.drawRect(
      bounds,
      paint
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            deep,
            night ? const Color(0xff1a4c65) : const Color(0xff21847c),
          ],
        ).createShader(bounds),
    );
    canvas.save();
    canvas.translate(size.width - 184, 0);
    paint.shader = null;
    const sun = Offset(121, 46);
    final gold = night ? const Color(0xffffebbb) : const Color(0xffffb569);
    canvas.drawCircle(sun, 36, paint..color = gold.withValues(alpha: .09));
    canvas.drawCircle(sun, 28, paint..color = gold.withValues(alpha: .18));
    canvas.drawCircle(sun, 21, paint..color = gold);
    if (night) {
      canvas.drawCircle(
        sun + const Offset(-8, -7),
        19,
        paint..color = const Color(0xff1a4a60),
      );
    }
    for (final p in const [
      Offset(43, 23),
      Offset(85, 31),
      Offset(101, 12),
      Offset(157, 50),
      Offset(71, 14),
    ]) {
      canvas.drawCircle(p, 1.1, paint..color = const Color(0xbafff1cc));
    }
    void fill(Path path, int color) =>
        canvas.drawPath(path, paint..color = Color(color));
    fill(
      Path()
        ..moveTo(0, 82)
        ..lineTo(42, 49)
        ..lineTo(56, 58)
        ..lineTo(84, 32)
        ..lineTo(118, 62)
        ..lineTo(145, 46)
        ..lineTo(184, 75)
        ..lineTo(184, 136)
        ..lineTo(0, 136)
        ..close(),
      night ? 0xff316478 : 0xff64b1a2,
    );
    fill(
      Path()
        ..moveTo(65, 50)
        ..lineTo(84, 32)
        ..lineTo(104, 50)
        ..lineTo(90, 44)
        ..lineTo(93, 49)
        ..lineTo(82, 42)
        ..lineTo(77, 47)
        ..lineTo(77, 43)
        ..close(),
      0xffe6f4df,
    );
    fill(
      Path()
        ..moveTo(0, 88)
        ..lineTo(48, 63)
        ..lineTo(72, 73)
        ..lineTo(105, 54)
        ..lineTo(130, 70)
        ..lineTo(184, 45)
        ..lineTo(184, 140)
        ..lineTo(0, 140)
        ..close(),
      night ? 0xff1c4656 : 0xff2a8378,
    );
    fill(
      Path()
        ..moveTo(0, 72)
        ..quadraticBezierTo(40, 64, 100, 82)
        ..quadraticBezierTo(146, 68, 184, 70)
        ..lineTo(184, 160)
        ..lineTo(0, 160)
        ..close(),
      night ? 0xff0b3241 : 0xff095749,
    );
    final trees = Path();
    for (final (x, y, h) in const [
      (52, 82, 21),
      (62, 83, 29),
      (73, 84, 21),
      (154, 80, 22),
      (167, 82, 34),
      (181, 81, 44),
    ]) {
      for (var i = 0; i < 3; i++) {
        final w = h * (.13 + i * .04);
        final base = y - h * (.42 - i * .24);
        trees
          ..moveTo(x - w, base)
          ..lineTo(x.toDouble(), base - h * .55)
          ..lineTo(x + w, base)
          ..close();
      }
    }
    canvas.drawPath(trees, paint..color = deep);
    fill(
      Path()
        ..moveTo(111, 75)
        ..cubicTo(161, 79, 63, 82, 108, 88)
        ..cubicTo(175, 97, 125, 106, 38, 128)
        ..lineTo(1, 128)
        ..cubicTo(105, 105, 173, 99, 105, 91)
        ..cubicTo(55, 83, 157, 79, 111, 75)
        ..close(),
      0xffffda96,
    );
    canvas.restore();
    canvas.drawRect(
      bounds,
      paint
        ..shader = LinearGradient(
          colors: [
            deep,
            deep.withValues(alpha: .93),
            deep.withValues(alpha: 0),
          ],
          stops: const [0, .38, .82],
        ).createShader(bounds),
    );
    canvas.drawRect(
      bounds,
      paint
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            deep.withValues(alpha: 0),
            deep.withValues(alpha: .94),
            deep,
          ],
          stops: const [.39, .73, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_MountainPass old) => night != old.night;
}
