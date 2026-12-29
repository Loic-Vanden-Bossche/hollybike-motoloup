import 'dart:math' as math;

import 'package:hollybike/event/member/club_page.dart';
import 'package:material_ui/material_ui.dart';

import 'sensors.dart';
import 'training_run.dart';

/// Render only observed values. Missing points split a series, even if a
/// neighboring observation is numerically identical.
class SensorChart extends StatefulWidget {
  final List<JsonMap> samples;
  const SensorChart({super.key, required this.samples});
  @override
  State<SensorChart> createState() => _SensorChartState();
}

class _SensorChartState extends State<SensorChart> {
  String? selected;
  @override
  Widget build(BuildContext context) {
    final available = sensorMetrics.keys
        .where((key) => widget.samples.any((s) => s[key] is num))
        .toList();
    if (available.isEmpty) return const Text('Capteurs · Non mesuré');
    final key = available.contains(selected) ? selected! : available.first;
    final values = widget.samples.map((s) => s[key]).whereType<num>();
    final stats = values.length;
    final average = values.fold<num>(0, (a, v) => a + v) / stats;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              for (final name in available)
                ChoiceChip(
                  label: Text(sensorMetrics[name]!.$1),
                  showCheckmark: false,
                  selected: key == name,
                  onSelected: (_) => setState(() => selected = name),
                ),
            ],
          ),
        ),
        Text(
          'Moyenne · ${sensorValue(key, average)}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        SizedBox(
          height: 108,
          child: CustomPaint(
            painter: _Signal(
              widget.samples,
              key,
              colors.secondary,
              colors.outlineVariant,
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(clockLabel(widget.samples.first['seconds'])),
            Text(clockLabel(widget.samples.last['seconds'])),
          ],
        ),
        Text(
          '$stats mesures disponibles. Les interruptions sont exclues de la moyenne.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _Signal extends CustomPainter {
  final List<JsonMap> samples;
  final String metric;
  final Color ink, base;
  _Signal(this.samples, this.metric, this.ink, this.base);
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = base
      ..strokeWidth = 1;
    for (int i = 1; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final values = samples.map((m) => m[metric]).whereType<num>();
    if (values.isEmpty) return;
    final min = values.reduce(math.min), max = values.reduce(math.max);
    final int first = samples.first['seconds'], last = samples.last['seconds'];
    final int span = math.max(last - first, 1);
    final intervals = <int>[
      for (var i = 1; i < samples.length; i++)
        samples[i]['seconds'] - samples[i - 1]['seconds'],
    ]..sort();
    final period = intervals.isEmpty ? 1 : intervals[intervals.length ~/ 2];
    line
      ..color = ink
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    Offset? prior;
    int before = 0;
    for (final point in samples) {
      final num? value = point[metric];
      if (value == null) {
        prior = null;
        continue;
      }
      final int at = point['seconds'];
      final x = (at - first) / span * size.width;
      final ratio = max == min ? .5 : (value - min) / (max - min);
      final pos = Offset(x, size.height - 5 - ratio * (size.height - 10));
      if (prior != null && at - before <= period + 1) {
        canvas.drawLine(prior, pos, line);
      }
      canvas.drawCircle(pos, 1.6, line);
      prior = pos;
      before = at;
    }
  }

  @override
  bool shouldRepaint(_Signal old) =>
      samples != old.samples ||
      metric != old.metric ||
      ink != old.ink ||
      base != old.base;
}
