import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_map.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import '../../test/event/visual_helpers.dart';
import '../studio/pass.dart';

const out = '../../marketing/output/presentation-client/raw/maps';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  testWidgets(
    'Guidage du Galibier • interface et positions synchronisées',
    (t) async {
      Directory('$out/hud').createSync(recursive: true);
      final pass = Pass(
        File('tool/studio/data/galibier.json').readAsStringSync(),
      );
      final session = GuideSession(pass.route);
      final frames = GuideMapFrames();
      final list = <Map<String, Object?>>[];
      final live = <List<Map<String, Object?>>>[];
      final start = DateTime(2027, 7, 17, 11, 4);
      final service = GuideConditionsService(
        LocalBulletin(pass, start),
        client: forecastClient(),
      );
      addTearDown(service.close);
      GuideConditions? report;
      double m = 48292;
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(414, 798);
      addTearDown(t.view.reset);
      for (int i = 0; i < 96; i++) {
        final now = start.millisecondsSinceEpoch + 500 * i;
        final v = pass.speed[pass.index(m)].clamp(6.1, 14.0);
        final course =
            pass.route.point(m - 5).heading(pass.route.point(m + 5)) % 360;
        expect(
          session.accept(GuideFix(pass.route.point(m), now, 3, v, course), now),
          true,
        );
        expect(session.deviated, isFalse);
        report ??= await t.runAsync(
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
            theme: HollyTheme.dark,
            debugShowCheckedModeBanner: false,
            home: GuidePanel(
              title: title,
              scene: scene,
              session: session,
              now: now,
              online: true,
              onlineMap: true,
              day: false,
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
        final view = t.widget<GuideMap>(find.byType(GuideMap));
        list.add(frames.next(view, reduced: false));
        live.add([
          for (final (j, name) in riders.indexed)
            {
              'id': j + 1,
              'name': name,
              'point': pass.route.point(Crew.metres(j, i / 2)).coordinates,
              'speed': Crew.speeds[j],
              'altitude': pass.altitude(Crew.metres(j, i / 2)),
            },
        ]);
        final layer = t.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('guide-overlay')),
        );
        await t.runAsync(() async {
          final image = await layer.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          File('$out/hud/${i.toString().padLeft(3, "0")}.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
        m += v * .5;
      }
      File('$out/guidance.json').writeAsStringSync(jsonEncode(list));
      File('$out/studio.json').writeAsStringSync(
        jsonEncode({
          'track': pass.track,
          'replay': jsonDecode(prepareReplay(pass.recording(0))),
          'weather': pass.forecastPlan(),
          'roadbook': pass.roadbook,
          'live': live,
        }),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
