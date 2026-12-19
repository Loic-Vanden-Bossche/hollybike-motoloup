import 'dart:math' as math;

import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'ride_summary.dart';

class TurnProfile extends StatefulWidget {
  final RideSummary ride;
  const TurnProfile({super.key, required this.ride});

  @override
  State<TurnProfile> createState() => _TurnProfileState();
}

class _TurnProfileState extends State<TurnProfile> {
  int? selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final r = widget.ride;
    final n = r.turns!;
    final bars = r.sectors;
    final max = bars.fold(0, math.max);
    final peak = bars.indexOf(max);
    final index = selected ?? peak;
    String description(int i) =>
        '${i + 1} sur ${bars.length}, ${bars[i]} virages';
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 450);
    final section = (r.distance ?? 0) / math.max(1, bars.length);
    final caption = theme.textTheme.bodySmall?.copyWith(
      color: c.onPrimaryContainer,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.secondary.withValues(alpha: .24)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              c.secondary.withValues(alpha: .14),
              c.primaryContainer,
            ),
            c.primaryContainer,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Icon(Icons.route_rounded, color: c.secondary),
                  Flexible(
                    child: Text(
                      '$n virage${n > 1 ? "s" : ""}',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              if (r.hairpins != null)
                Text(
                  'dont ${r.hairpins} épingle${r.hairpins! > 1 ? "s" : ""}',
                  style: caption,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 6,
            children: [
              for (final (icon, label) in [
                (Icons.turn_left_rounded, '${r.left} à gauche'),
                (Icons.turn_right_rounded, '${r.right} à droite'),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(icon, size: 18, color: c.secondary),
                    Flexible(
                      child: Text(label, style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
            ],
          ),
          if (max > 0 && section > 0) ...[
            const SizedBox(height: 16),
            Text('Virages le long du trajet', style: caption),
            Semantics(
              label: 'Portion du trajet',
              value: description(index),
              increasedValue: index + 1 < bars.length
                  ? description(index + 1)
                  : null,
              decreasedValue: index > 0 ? description(index - 1) : null,
              onIncrease: index < bars.length - 1
                  ? () => setState(() => selected = index + 1)
                  : null,
              onDecrease: index > 0
                  ? () => setState(() => selected = index - 1)
                  : null,
              child: LayoutBuilder(
                builder: (_, bounds) {
                  void select(double x) {
                    final position = (x / bounds.maxWidth * bars.length)
                        .floor()
                        .clamp(0, bars.length - 1);
                    if (position != index) setState(() => selected = position);
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTapUp: (d) => select(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => select(d.localPosition.dx),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      builder: (_, value, _) => CustomPaint(
                        size: Size(bounds.maxWidth, 74),
                        painter: _SectorChart(
                          bars,
                          index,
                          max,
                          c.secondary,
                          HollyTheme.scheduled(theme.brightness),
                          value,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Départ', style: caption),
                Text('Arrivée', style: caption),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: c.secondary.withValues(alpha: .18)),
            const SizedBox(height: 12),
            Text(
              index == peak
                  ? 'Portion la plus sinueuse'
                  : 'Portion ${index + 1} sur ${bars.length}',
              style: theme.textTheme.labelLarge?.copyWith(
                color: c.secondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Km ${rideNumber(index * section / 1000)} à ${rideNumber((index + 1) * section / 1000)}  ·  ${bars[index]} virage${bars[index] > 1 ? "s" : ""}',
              style: theme.textTheme.bodyMedium,
            ),
          ],
          if (r.density != null) ...[
            const SizedBox(height: 6),
            Text(
              '${rideNumber(r.density!)} virages / 10 km en moyenne',
              style: caption,
            ),
          ],
        ],
      ),
    );
  }
}

class _SectorChart extends CustomPainter {
  final List<int> bars;
  final int selected, peak;
  final Color accent, other;
  final double progress;
  const _SectorChart(
    this.bars,
    this.selected,
    this.peak,
    this.accent,
    this.other,
    this.progress,
  );
  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / bars.length;
    final bottom = size.height - 6;
    final level = (bottom - 10) / peak;
    final line = Paint()..color = other.withValues(alpha: .18);
    for (final y in [
      bottom,
      bottom - peak * level / 2,
      bottom - peak * level,
    ]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    for (var i = 0; i < bars.length; i++) {
      final chosen = i == selected;
      final height = math.max(2.0, bars[i] * level * progress);
      final rect = Rect.fromLTWH(
        (i + .14) * step,
        bottom - height,
        step * .72,
        height,
      );
      final color = chosen ? accent : other;
      final shape = RRect.fromRectAndRadius(rect, const Radius.circular(4));
      final fill = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: chosen ? 1 : .7),
            color.withValues(alpha: chosen ? .54 : .17),
          ],
        ).createShader(rect);
      canvas.drawRRect(shape, fill);
      if (chosen) {
        canvas.drawCircle(
          Offset(rect.center.dx, rect.top - 5),
          3,
          Paint()..color = accent,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SectorChart old) =>
      bars != old.bars ||
      selected != old.selected ||
      progress != old.progress ||
      accent != old.accent ||
      other != old.other;
}
