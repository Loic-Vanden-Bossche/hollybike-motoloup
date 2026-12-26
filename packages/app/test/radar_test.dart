import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/weather/services/radar_service.dart';
import 'package:hollybike/weather/widgets/radar_playback.dart';
import 'package:hollybike/weather/widgets/radar_controls.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

void main() {
  loadVisualFonts();
  const host = 'https://tilecache.rainviewer.com';
  final end = DateTime(2026, 12, 26, 14, 10).millisecondsSinceEpoch ~/ 1000;
  late int now;
  DateTime clock() => DateTime.fromMillisecondsSinceEpoch(now * 1000);
  Map<String, Object> frame(int time) => {
    'time': time,
    'path': '/v2/radar/abc$time',
  };
  Map<String, Object> body(int time) => {
    'host': host,
    'radar': {
      'past': [for (int i = 12; i >= 0; i--) frame(time - i * 600)],
    },
  };
  RadarTimeline timeline(int time) =>
      RadarTimeline.parse(body(time), clock: clock);
  setUp(() => now = end);

  test('Le manifeste ordonne les images observées et refuse les sources non prévues', () {
    final parsed = RadarTimeline.parse({
      'host': host,
      'radar': {
        'past': [
          frame(end),
          frame(end - 1200),
          frame(end - 9000),
          frame(end + 600),
          frame(end),
          {'time': end - 600, 'path': '/v2/radar/../foreign'},
          {'time': end - 1800, 'path': 'https://example.invalid/e.png'},
        ],
        'nowcast': [frame(end + 3600)],
      },
    }, clock: clock);
    expect(parsed.times, [end - 1200, end]);
    expect(parsed.pathFor(end), '/v2/radar/abc$end');
    for (final invalid in [
      {
        ...body(end),
        'host': 'https://tilecache.rainviewer.com.example.invalid',
      },
      body(end - 3600),
      {
        'host': host,
        'radar': {'past': []},
      },
      null,
    ]) {
      expect(
        () => RadarTimeline.parse(invalid, clock: clock),
        throwsFormatException,
      );
    }
  });

  test('Mutualise les requêtes publiques, signale le retard, expire hors connexion', () async {
    int calls = 0;
    final service = RadarService(
      clock: clock,
      client: MockClient((request) async {
        expect(
          request.url.toString(),
          'https://api.rainviewer.com/public/weather-maps.json',
        );
        expect(request.headers.containsKey('authorization'), isFalse);
        calls++;
        if (calls == 1) return http.Response(jsonEncode(body(end)), 200);
        if (calls == 2) return http.Response(jsonEncode(body(end - 600)), 200);
        return http.Response('', 503);
      }),
    );
    final results = await Future.wait([
      service.load(),
      service.load(refresh: true),
    ]);
    expect(results.first, same(results.last));
    now += 230;
    expect(await service.load(), same(results.first));
    expect(calls, 1);
    expect((await service.load(refresh: true)).latest, end);
    expect(calls, 2);
    now += 1200;
    expect((await service.load()).stale, isTrue);
    now += 1800;
    await expectLater(service.load(), throwsFormatException);
  });

  testWidgets(
    'Lecture synchronisée, glissement sans rafale, changement de créneau et veille',
    (t) async {
      final calls = <int>[];
      final p = RadarPlayback((time, opacity, path) {
        calls.add(time);
        expectSync(path, frame(time)['path']);
      });
      addTearDown(p.dispose);
      p.update(timeline(now));
      expect(p.shown, isNull);
      p.complete(end, ok: true);
      p.toggle();
      expect(p.shown, end);
      await t.pump(const Duration(seconds: 4));
      expect(calls, [end, end - 7200]);
      p.complete(end - 7200, ok: true);
      p.select(2, dragging: true);
      p.select(9, dragging: true);
      expect(calls, hasLength(2));
      p.select(9);
      p.complete(end - 7200, ok: true);
      expect(p.loading, isTrue);
      p.complete(end - 1800, ok: true);
      p.toggle();
      p.complete(end - 1200, ok: true);
      now += 600;
      p.update(timeline(now));
      await t.pump(const Duration(milliseconds: 800));
      expect(calls.last, end - 600);
      p.suspend();
      p.complete(end - 600, ok: true);
      await t.pump(const Duration(minutes: 1));
      expect(p.shown, isNull);
      expect(p.playing, isFalse);
      p.update(timeline(now));
      expect(calls.last, now);
      await t.pump(const Duration(seconds: 16));
      expect(p.failed, isTrue);
      expect(p.shown, isNull);
    },
  );

  for (final wideText in [false, true]) {
    testWidgets(
      'Commandes du radar, lecture, légende et textes agrandis · $wideText',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(wideText ? 320 : 390, 630);
        addTearDown(t.view.reset);
        final key = GlobalKey();
        final p = RadarPlayback((time, opacity, path) {});
        addTearDown(p.dispose);
        p.update(timeline(end));
        p.complete(end, ok: true);
        var refresh = 0;
        await t.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: wideText ? HollyTheme.light : HollyTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(wideText ? 1.8 : 1)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    RepaintBoundary(
                      key: key,
                      child: Material(
                        color: (wideText ? HollyTheme.light : HollyTheme.dark)
                            .colorScheme
                            .primaryContainer,
                        child: ListenableBuilder(
                          listenable: p,
                          builder: (_, _) => RadarControls(
                            player: p,
                            settings: () {},
                            refresh: () => refresh++,
                          ),
                        ),
                      ),
                    ),
                    RadarSettings(value: .78, onChanged: (v) => p.opacity = v),
                  ],
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Observé à 14 h 10 · 26/12'), findsOneWidget);
        await capture(
          t,
          key,
          wideText ? 'radar-grand-texte' : 'radar-commandes',
        );
        await t.tap(find.byTooltip('Lire les observations'));
        await t.pump();
        expect(p.playing, isTrue);
        await t.tap(find.byTooltip('Mettre en pause'));
        await t.pump();
        expect(p.playing, isFalse);
        p.complete(end - 7200, ok: false);
        await t.pump();
        expect(find.text('Image indisponible'), findsOneWidget);
        await t.tap(find.byTooltip('Actualiser le radar'));
        expect(refresh, 1);
        expect(t.takeException(), isNull);
      },
    );
  }
}
