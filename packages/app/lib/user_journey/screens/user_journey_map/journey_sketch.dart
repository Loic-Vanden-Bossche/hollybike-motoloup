import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:hollybike/journey/map_palette.dart';
import 'package:hollybike/offline/journal_timeline.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'models/user_journey_metric_layer.dart';
import 'user_journey_map_metric_building.dart';

part 'widgets/user_journey_map_metric_picker.dart';
part 'widgets/user_journey_map_metric_legend.dart';

/// Local fallback for devices without WebGL. It shares the downloaded file
/// with the WebView, so losing a graphics context needs no new HTTP request.
class JourneySketch extends StatefulWidget {
  const JourneySketch({
    super.key,
    required this.source,
    required this.event,
    required this.photos,
    required this.riders,
    required this.onRetry,
    this.selection,
  });

  final Future<String?> source;
  final bool event;
  final List<List<double>> photos;
  final List<List<double>> riders;
  final List<double>? selection;
  final VoidCallback onRetry;

  @override
  State<JourneySketch> createState() => _JourneySketchState();
}

class _JourneySketchState extends State<JourneySketch> {
  Future<SketchTrack?>? _track;
  String? _selectedMetric;
  MapPalette? _palette;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final palette = mapPalette(Theme.of(context).colorScheme);
    if (_track != null && _palette == palette) return;
    _palette = palette;
    final builder = JourneyTrackBuilder(
      clubRamp: palette == null
          ? null
          : [
              Color.lerp(palette.base, palette.accent, .79)!.toARGB32(),
              palette.accent.toARGB32(),
              Color.lerp(palette.accent, palette.ink, .53)!.toARGB32(),
              palette.action.toARGB32(),
              Color.lerp(palette.action, palette.ink, .66)!.toARGB32(),
            ],
    );
    _track = widget.source.then((raw) async {
      if (raw == null) return null;
      return compute(builder.parse, raw);
    });
  }

  int? _cursor;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => FutureBuilder<SketchTrack?>(
    future: _track,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final lines = snapshot.data?.lines ?? const <List<List<double>>>[];
      final gaps = snapshot.data?.gaps ?? const <JournalGap>[];
      final metrics = snapshot.data?.metrics ?? const <JourneyMetricLayer>[];
      final metric = metrics.where((m) => m.key == _selectedMetric).firstOrNull;
      final hasData =
          lines.isNotEmpty ||
          widget.photos.isNotEmpty ||
          widget.riders.isNotEmpty;
      final cursor = _cursor;
      final selected = cursor == null || metric == null
          ? widget.selection
          : lines.first[metric.chartCoordinateIndices[cursor]];
      final scheme = Theme.of(context).colorScheme;
      return ColoredBox(
        color: scheme.surface,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 72, 12, widget.event ? 90 : 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (hasData)
                Expanded(
                  child: InteractiveViewer(
                    maxScale: 12,
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _SketchPainter(
                        lines,
                        metric?.segmentColors,
                        widget.photos,
                        widget.riders,
                        selected,
                        scheme,
                      ),
                    ),
                  ),
                ),
              if (gaps.isNotEmpty)
                JournalTimeline(gaps: gaps, compact: true)
              else
                TextButton.icon(
                  onPressed: widget.onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(
                    hasData
                        ? 'Tracé simplifié · Réessayer la carte'
                        : 'Carte indisponible · Réessayer',
                    textAlign: TextAlign.center,
                  ),
                ),
              if (!widget.event && metrics.isNotEmpty)
                Flexible(
                  flex: _expanded ? 2 : 1,
                  fit: FlexFit.loose,
                  child: SingleChildScrollView(
                    child: _MetricLegend(
                      metric: metric,
                      metrics: metrics,
                      selectedMetricKey: metric?.key,
                      onMetricChanged: (key) => setState(() {
                        _selectedMetric = key;
                        _cursor = null;
                        _expanded = key != null;
                      }),
                      isExpanded: _expanded,
                      onToggleExpanded: () =>
                          setState(() => _expanded = !_expanded),
                      selectedChartPointIndex: _cursor,
                      onChartPointSelected: (index) => setState(() {
                        _cursor =
                            index != null &&
                                index >= 0 &&
                                index <
                                    (metric?.chartCoordinateIndices.length ?? 0)
                            ? index
                            : null;
                      }),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _SketchPainter extends CustomPainter {
  _SketchPainter(
    this.lines,
    this.colors,
    this.photos,
    this.riders,
    this.selected,
    this.scheme,
  );
  final List<List<List<double>>> lines;
  final List<int>? colors;
  final List<List<double>> photos;
  final List<List<double>> riders;
  final List<double>? selected;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 32) return;
    final points = lines
        .expand((line) => line)
        .followedBy(photos)
        .followedBy(riders);
    final origin = points.first.first;
    double x(List<double> p) => (p.first - origin + 540) % 360 - 180;
    var west = double.infinity, east = double.negativeInfinity;
    var south = double.infinity, north = double.negativeInfinity;
    for (final p in points) {
      west = math.min(west, x(p));
      east = math.max(east, x(p));
      south = math.min(south, p[1]);
      north = math.max(north, p[1]);
    }
    final ratio = math.cos((north + south) * math.pi / 360);
    final scale = math.min(
      1e9,
      math.min(
        (size.width - 32) / ((east - west) * ratio),
        (size.height - 32) / (north - south),
      ),
    );
    Offset project(List<double> p) => Offset(
      size.width / 2 + (x(p) - (west + east) / 2) * ratio * scale,
      size.height / 2 - (p[1] - (north + south) / 2) * scale,
    );
    final paint = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final line in lines) {
      var a = project(line.first);
      for (var i = 1; i < line.length; i++) {
        final b = project(line[i]);
        paint.color = colors == null ? scheme.secondary : Color(colors![i - 1]);
        canvas.drawLine(a, b, paint);
        a = b;
      }
    }
    void pin(List<double> p, Color color, double radius) {
      final center = project(p);
      canvas.drawCircle(center, radius + 2, paint..color = scheme.surface);
      canvas.drawCircle(center, radius, paint..color = color);
    }

    final marker = scheme.isClub ? scheme.copper : const Color(0xFFFF9657);
    if (lines.isNotEmpty) {
      pin(lines.first.first, scheme.secondary, 6);
      pin(lines.last.last, marker, 5);
    }
    for (final p in photos) {
      pin(p, scheme.tertiary, 3);
    }
    for (final p in riders) {
      pin(p, scheme.onSurface, 5);
    }
    if (selected case final point?) pin(point, marker, 8);
  }

  @override
  bool shouldRepaint(_SketchPainter old) =>
      old.lines != lines ||
      old.colors != colors ||
      old.photos != photos ||
      old.riders != riders ||
      old.selected != selected ||
      old.scheme != scheme;
}
