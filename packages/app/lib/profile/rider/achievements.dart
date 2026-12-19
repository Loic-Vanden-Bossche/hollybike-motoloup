import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'logbook.dart';
import 'rider_atlas.dart';

class Achievements extends StatelessWidget {
  final Logbook book;
  final RiderAtlas? atlas;
  final DateTime now;
  const Achievements({
    super.key,
    required this.book,
    required this.atlas,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final medals = [
      (
        'Premiers tours',
        'Enregistrer une balade',
        Icons.flag_rounded,
        book.outings,
        1,
      ),
      (
        'En bonne compagnie',
        'Rouler avec 5 compagnons',
        Icons.groups_rounded,
        book.companions,
        5,
      ),
      (
        'Au sommet',
        'Découvrir un col',
        Icons.terrain_rounded,
        atlas?.passes.length,
        1,
      ),
      (
        'Curiosité locale',
        'Visiter 3 départements',
        Icons.explore_rounded,
        atlas?.departments.length,
        3,
      ),
      (
        'Grand tourisme',
        'Cumuler 1 000 km',
        Icons.route_rounded,
        book.distance() ~/ 1000,
        1000,
      ),
      (
        'Sans frontières',
        'Rouler dans 2 pays',
        Icons.public_rounded,
        atlas?.countries.length,
        2,
      ),
      (
        'Habitué du club',
        'Participer à 10 balades',
        Icons.event_available_rounded,
        book.outings,
        10,
      ),
      (
        'Premier anniversaire',
        'Un an depuis la première balade',
        Icons.cake_outlined,
        book.years(now),
        1,
      ),
    ];
    final unlocked = medals.where((e) => (e.$4 ?? 0) >= e.$5).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
        Text(
          MediaQuery.sizeOf(context).width - 32 <
                  MediaQuery.textScalerOf(context).scale(320)
              ? 'Mes badges'
              : 'Mes accomplissements',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        Text(
          '$unlocked sur ${medals.length} débloqués',
          style: TextStyle(color: c.secondary, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (_, box) {
            final one =
                box.maxWidth < MediaQuery.textScalerOf(context).scale(296);
            final columns = one ? 1 : 2;
            Widget medal(int i) {
              final item = medals[i];
              return Expanded(
                child: _Medal(
                  title: item.$1,
                  goal: item.$2,
                  icon: item.$3,
                  count: item.$4,
                  target: item.$5,
                  index: i,
                ),
              );
            }

            return Column(
              spacing: 12,
              children: [
                for (var i = 0; i < medals.length; i += columns)
                  IntrinsicHeight(
                    child: Row(
                      spacing: 12,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        medal(i),
                        if (!one && i + 1 < medals.length) medal(i + 1),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Text(
          'Calculés à partir de vos trajets enregistrés. Les découvertes géographiques restent des estimations.',
          style: TextStyle(color: c.onPrimaryContainer, fontSize: 13),
        ),
      ],
    );
  }
}

class _Medal extends StatelessWidget {
  final String title, goal;
  final IconData icon;
  final int? count;
  final int target, index;
  const _Medal({
    required this.title,
    required this.goal,
    required this.icon,
    required this.count,
    required this.target,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final done = (count ?? 0) >= target;
    final tone = done
        ? (index.isEven ? c.tertiary : c.secondary)
        : c.onPrimaryContainer;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: tone.withValues(alpha: done ? .38 : .13)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(
              tone.withValues(alpha: done ? .15 : .03),
              c.primaryContainer,
            ),
            c.primaryContainer,
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            TweenAnimationBuilder<double>(
              key: ValueKey(done),
              duration: reduced
                  ? Duration.zero
                  : Duration(milliseconds: 540 + index * 60),
              curve: Curves.easeOutCubic,
              tween: Tween(begin: 0, end: 1),
              builder: (_, v, child) => Transform.rotate(
                angle: (v - 1) * .34,
                child: Transform.scale(
                  scale: .68 + .32 * v,
                  child: CustomPaint(
                    painter: _Insignia(tone, done, v),
                    child: child,
                  ),
                ),
              ),
              child: SizedBox.square(
                dimension: 80,
                child: Icon(icon, size: 30, color: tone),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: c.onPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              goal,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: c.onPrimaryContainer,
                height: 1.35,
              ),
            ),
            const Spacer(),
            const SizedBox(height: 10),
            if (done)
              Text(
                '✓  Obtenu',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: tone,
                ),
              )
            else if (count == null)
              const Text('Calcul en cours…', style: TextStyle(fontSize: 12))
            else
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: count! / target,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Text(
                    '$count / $target',
                    style: TextStyle(fontSize: 11, color: c.onPrimaryContainer),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Insignia extends CustomPainter {
  final Color tone;
  final bool unlocked;
  final double t;
  _Insignia(this.tone, this.unlocked, this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final shape = Path()
      ..addPolygon([
        for (int i = 0; i < 6; i++)
          center + Offset.fromDirection(math.pi * i / 3 - math.pi / 2, 36),
      ], true);
    if (unlocked) canvas.drawShadow(shape, tone, 6, true);
    final box = Offset.zero & size;
    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tone.withValues(alpha: .45),
            tone.withValues(alpha: .06),
            tone.withValues(alpha: .24),
          ],
        ).createShader(box),
    );
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..shader = SweepGradient(
        colors: [
          tone,
          tone.withValues(alpha: .22),
          tone,
          tone.withValues(alpha: .3),
          tone,
        ],
        transform: GradientRotation(t * math.pi),
      ).createShader(box);
    canvas.drawPath(shape, rim);
    canvas.drawCircle(center, 24, rim..strokeWidth = 1);
    if (unlocked) {
      for (final angle in [0.0, math.pi]) {
        canvas.drawCircle(
          center + Offset.fromDirection(angle, 28),
          1.6,
          Paint()..color = tone,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Insignia old) =>
      old.tone != tone || old.t != t || old.unlocked != unlocked;
}
