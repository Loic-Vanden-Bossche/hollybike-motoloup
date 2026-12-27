import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_map.dart';
import 'package:hollybike/journey/navigation/guide_detour.dart';
import 'package:hollybike/fuel/fuel_selection.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import '../../test/event/visual_helpers.dart';
import '../studio/pass.dart';

const out = '../../marketing/output/presentation-client/raw/maps';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  testWidgets(
    'Du Bourg à Valloire • situations rencontrées',
    (t) async {
      Directory('$out/hud-extra').createSync(recursive: true);
      final pass = Pass(
        File('tool/studio/data/galibier.json').readAsStringSync(),
      );
      const followUp = bool.fromEnvironment('REJOIN_ONLY');
      final list = <String, Map<String, Object?>>{};
      // Adapt the date only to the 15-day forecast window of RouteWeather.
      final today = DateTime.now();
      final start = DateTime(today.year, today.month, today.day, 9, 30);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(414, 798);
      addTearDown(t.view.reset);
      final route = pass.route;
      var session = GuideSession(route);
      var now = start.millisecondsSinceEpoch;
      void advance(double m, {int wait = 1000, Location? override}) {
        now += wait;
        final course = pass.heading(m);
        expect(
          session.accept(
            GuideFix(
              override ?? route.point(m),
              now,
              3,
              m >= route.length || override != null ? 0 : 8,
              course,
            ),
            now,
          ),
          true,
        );
      }

      Future<void> record(String key, {bool day = true}) async {
        if (followUp && key != 'origine') return;
        final service = GuideConditionsService(
          LocalBulletin(pass, DateTime.fromMillisecondsSinceEpoch(now)),
          client: forecastClient(),
        );
        addTearDown(service.close);
        final report = await t.runAsync(
          () => service.load(session, now, weather: true),
        );
        final scene = GuideScene.read(
          session,
          now,
          conditions: report,
          weatherEnabled: true,
          includePins: true,
        );
        await t.pumpWidget(
          MaterialApp(
            theme: day ? HollyTheme.light : HollyTheme.dark,
            debugShowCheckedModeBanner: false,
            home: GuidePanel(
              title: title,
              scene: scene,
              session: session,
              now: now,
              online: true,
              onlineMap: true,
              day: day,
              voice: true,
              preparing: false,
              recalculate: true,
              onVoice: () {},
              onSun: () {},
              onRecalculate: () {},
              onDetails: () {},
              retry: () {},
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 500));
        await t.pump(const Duration(milliseconds: 500));
        final view = t.widget<GuideMap>(find.byType(GuideMap));
        list[key] = GuideMapFrames().next(view, reduced: false);
        final layer = t.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('guide-overlay')),
        );
        await t.runAsync(() async {
          final image = await layer.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          File('$out/hud-extra/$key.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      // The selected forecourt, entry and exit are the fixture in scenario.js.
      final choice = FuelSelection(
        name: 'Carrefour Market · Le Bourg-d’Oisans',
        point: route.point(1370).coordinates,
        entry: 0,
        exit: 2870,
        route: {
          'shape': [
            for (final (i, m) in route.distances.indexed)
              if (m < 2870) route.path[i].coordinates,
            route.point(2870).coordinates,
          ],
          'seconds': 363,
          'meters': 3115,
          'extraMeters': 245,
          'extraSeconds': 80,
          'toPumpMeters': 1493,
        },
      );
      advance(0, override: route.point(0));
      await record('depart');
      expect(session.addStop(GuideDetour.prepare((route, choice)), now), true);
      await record('station');
      expect(session.removeStop(), true);
      advance(0, override: route.point(0));
      await record('annuler');
      session = GuideSession(route);
      now += 59000;
      final circle = route.cues.firstWhere(
        (cue) => cue.direction == Direction.circle,
      );
      final near = circle.at - 65;
      advance(near);
      expect(session.next.direction, Direction.circle);
      await record('nuit', day: false);
      await record('jour');
      advance(near + 38, wait: 4800);
      await record('rond');
      session = GuideSession(route);
      now = DateTime(
        today.year,
        today.month,
        today.day,
        10,
        6,
      ).millisecondsSinceEpoch;
      advance(28600);
      await record('avance');
      now += 12500;
      expect(session.fresh(now), false);
      await record('perte');
      advance(28720);
      expect(session.fresh(now), true);
      await record('reprise');
      final here = route.point(28720);
      final away = Location(here.x, here.y + .00062);
      advance(28720, wait: 8000, override: away);
      advance(28720, wait: 2500, override: away);
      advance(28720, wait: 2500, override: away);
      expect(session.deviated, true);
      await record('ecart');
      final req = session.request(now)!;
      final link = <List<double>>[
        [...req.start.coordinates, 0],
      ];
      double metres = 0;
      for (final point in [
        here,
        for (final (i, m) in route.distances.indexed)
          if (m > 28720 && m < req.target) route.path[i],
        req.end,
      ]) {
        metres += Location.read(link.last).distance(point);
        link.add([...point.coordinates, metres]);
      }
      expect(
        session.install(req, GuideRoute.read({'points': link}), now),
        true,
      );
      await record('liaison');
      advance(28735, wait: 8500);
      expect(session.off, false);
      await record('retour');
      if (followUp) {
        for (double m = 28743; m <= req.target; m += 8) {
          advance(m);
        }
        advance(req.target + 6);
        expect(session.connector, isNull);
        expect(session.current, same(route));
        expect(session.off, false);
        expect(session.fresh(now), true);
        await record('origine');
        File('$out/rejoin.json').writeAsStringSync(jsonEncode(list));
        return;
      }
      session = GuideSession(route);
      now = DateTime(
        today.year,
        today.month,
        today.day,
        11,
        17,
      ).millisecondsSinceEpoch;
      advance(54765);
      await record('travaux');
      session = GuideSession(route);
      now = DateTime(
        today.year,
        today.month,
        today.day,
        11,
        35,
        49,
      ).millisecondsSinceEpoch;
      advance(route.length - 60);
      await record('finale');
      advance(route.length, wait: 8000);
      expect(session.arrived, true);
      await record('arrivee');
      File('$out/extra.json').writeAsStringSync(jsonEncode(list));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
