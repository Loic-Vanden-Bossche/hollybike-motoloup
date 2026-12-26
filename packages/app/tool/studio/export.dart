// flutter test --no-pub tool/studio/export.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/app/route_motion.dart';
import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/profile/rider/atlas_paper.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

String hex(Color c) => '#${c.toARGB32().toRadixString(16).substring(2)}';

Map<String, Object> palette(ThemeData theme) {
  final c = theme.colorScheme;
  return {
    'base': hex(c.primary),
    'card': hex(c.primaryContainer),
    'ink': hex(c.onPrimary),
    'muted': hex(c.onPrimaryContainer),
    'line': hex(c.outlineVariant),
    'accent': hex(c.secondary),
    'copper': hex(c.copper),
    'surface': hex(c.surface),
    'onCopper': hex(c.onCopper),
    'error': hex(c.error),
    'warm': hex(c.tertiary),
    'graph': hex(HollyTheme.scheduled(c.brightness)),
    'atlas': AtlasPaper(c.brightness == Brightness.light).toJson(),
  };
}

void main() {
  testWidgets('Export Virage and the native home landscape', (tester) async {
    const dir = '../../marketing/assets';
    final theme = HollyTheme.dark;
    expect(theme.textTheme.titleLarge!.fontFamily, 'Inter');
    const encoder = JsonEncoder.withIndent('  ');
    final contract = {
      'version': 1,
      'name': 'HollyBike',
      'origins': [
        'lib/theme/holly_theme.dart',
        'lib/theme/widgets/brand.dart',
        'lib/theme/spacing.dart',
        'lib/app/route_motion.dart',
        'lib/profile/rider/atlas_paper.dart',
        'lib/event/home/home_landscape.dart',
      ],
      'logo': 'packages/app/assets/icon/icon.png',
      'wordmark': 'packages/app/assets/icon/brand.png',
      'font': 'packages/app/fonts/Inter-Variable.ttf',
      'family': 'Inter',
      'fallback': false,
      'dark': palette(theme),
      'light': palette(HollyTheme.light),
      'type': [
        for (final t in [
          theme.textTheme.titleLarge!,
          theme.textTheme.titleMedium!,
          theme.textTheme.titleSmall!,
        ])
          {
            'size': t.fontSize,
            'weight': t.fontWeight!.value,
            'spacing': t.letterSpacing,
          },
      ],
      'spacing': [
        RideSpacing.small,
        RideSpacing.gap,
        RideSpacing.inset,
        RideSpacing.section,
      ],
      'motion': {
        'in': pageEnter.inMilliseconds,
        'out': pageExit.inMilliseconds,
        'curve': 'easeOutCubic',
      },
      'reference': {
        'buttonRadius': 14,
        'panelRadius': 24,
        'border': 1,
        'contoursOpacity': .13,
        'guideDay': '#006052',
        'guideNight': '#53edcb',
        'guideTurn': '#ffa361',
      },
      'poster': {
        'width': 1440,
        'height': 2560,
        'margin': 92,
        'weight': 800,
        'bezel': 22,
        'shadow': .36,
      },
    };
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 720,
                height: 300,
                child: HomeLandscape(
                  now: DateTime(2026, 7, 10, 19),
                  sky: Sky.clear,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 4);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await File('$dir/landscape.png').writeAsBytes(data!.buffer.asUint8List());
      await File('$dir/brand.json')
          .writeAsString('${encoder.convert(contract)}\n');
    });
  });
}
