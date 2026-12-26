import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_map.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/offline/guide_pack.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const account = (deviceId: 'bike', host: 'local', email: 'rider@test');
  final route = GuideRoute.read({
    'points': [
      [-.005, 45, 0],
      [.025, 45, 2360],
    ],
  });
  final start = route.path.first;
  final end = route.path.last;
  late OfflineLibrary library;
  late GuideSession session;
  late GuidePack saved;
  late Map<String, int> files;
  late int now;
  setUp(() {
    now = DateTime.now().millisecondsSinceEpoch;
    library = OfflineLibrary(
      api: (_, [data]) => throw StateError('unexpected network request'),
      directory: () => throw StateError('unexpected file lookup'),
      session: account,
      live: () async => false,
    );
    files = {};
    final pack = Pack(Directory('unavailable-download'), {
      'event': 10,
      'day': '2026-10-19',
      'steps': [
        {'id': 42},
      ],
      'saved': now - const Duration(hours: 3).inMilliseconds,
      'prices': now - const Duration(days: 1).inMilliseconds,
      'map': {'terrain': 9, 'files': files},
      'stations': [
        for (final (name, x) in [
          ('Far', .8),
          ('Nearest', -.004),
          ('Next', -.003),
        ])
          {
            'point': [x, 45],
            'brand': name,
            'ville': 'Village',
            'adresse': 'Route du col',
            'fuels': {
              'SP98': {'price': 1.959, 'updated': now},
            },
          },
        {
          'point': [90, 180],
        },
      ],
    });
    library.dayPacks[(10, pack.day!)] = pack;
    saved = GuidePack(library, pack);
    files[saved.key(start, 12)] = 20;
    session = GuideSession(route)..accept(GuideFix(start, now, 3, 0, 0), now);
  });
  tearDown(() => library.dispose());

  test(
    'only use a matching download and stop after removal or account change',
    () async {
      expect(
        GuidePack.resolve(library, account, 10, 42, requested: saved),
        same(saved),
      );
      expect(
        GuidePack.resolve(library, account, 10, 43, requested: saved),
        isNull,
      );
      expect(
        GuidePack.resolve(library, account, 11, 42, requested: saved),
        isNull,
      );
      expect(
        GuidePack.resolve(library, account, null, null, route: route),
        isNotNull,
      );
      const other = (deviceId: 'new', host: 'local', email: 'rider@test');
      expect(GuidePack.resolve(library, other, 10, 42), isNull);
      expect(await saved.tile('../pack.json'), isNull);
      library.dayPacks.clear();
      expect(saved.zoom(start), isNull);
      expect(saved.pins(session, valid: true), isEmpty);
      expect(
        GuidePack.resolve(library, account, 10, 42, requested: saved),
        isNull,
      );
    },
  );

  test(
    'warn at the edge, recover on return and degrade only evicted tiles',
    () async {
      // At Greenwich the route crosses a tile boundary at every zoom.
      expect(saved.zoom(start), 12);
      expect(saved.status(session, now), contains('FIN DE ZONE'));
      expect(saved.zoom(end), isNull);
      final outside = GuideSession(route)
        ..accept(GuideFix(end, now, 3, 0, 0), now);
      expect(saved.status(outside, now), contains('HORS ZONE'));
      files[saved.key(end, 12)] = 20;
      expect(saved.status(session, now), contains('3 h'));
      files[saved.key(start, 11)] = 20;
      expect(await saved.tile(saved.key(start, 12)), isNull);
      expect(saved.zoom(start), 11);
      expect(saved.zoom(end), 12);
      files.clear();
      expect(saved.status(session, now), 'TRACÉ SEUL');
    },
  );

  test('the local frame exposes zoom levels and close pins, never the station catalog', () {
    final pins = saved.pins(session, valid: true).toList();
    expect(pins.map((p) => p.kind), ['station', 'station']);
    expect(pins.first.point.x, -.004);
    expect(saved.pins(session, valid: false), isEmpty);
    final view = GuideMap(
      session: session,
      saved: saved,
      online: false,
      day: true,
      valid: true,
      pins: pins,
      insets: EdgeInsets.zero,
      fallback: const SizedBox(),
    );
    final frames = GuideMapFrames();
    final script = frames.script(view, reduced: false, localZoom: 12)!;
    expect(script, contains('"saved":{"vector":12,"terrain":9}'));
    expect(script, contains('station'));
    expect(script, isNot(contains('Nearest')));
    expect(script, isNot(contains('rider@test')));
    expect(frames.script(view, reduced: false, localZoom: 12), isNull);
    session.suspend();
    expect(saved.pins(session, valid: true), isEmpty);
  });

  testWidgets('stopped rider sees dated nearby prices even without a basemap', (
    t,
  ) async {
    files.clear();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: SingleChildScrollView(
              child: SizedBox(
                width: 320,
                child: GuidePackDetails(saved: saved, session: session),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Tracé seul hors connexion'), findsOneWidget);
    expect(find.textContaining('DGCCRF · 1 j'), findsOneWidget);
    await t.ensureVisible(find.text('Stations enregistrées'));
    await t.tap(find.text('Stations enregistrées'));
    await t.pumpAndSettle();
    expect(find.text('Nearest · Village'), findsOneWidget);
    expect(find.textContaining('SP98 · 1,959'), findsNWidgets(2));
    expect(find.textContaining('Far'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'offline renderer stays active across retries and falls back without looping',
    (t) async {
      late VoidCallback failOnline, failLocal, readyLocal;
      const trace = ValueKey('trace'),
          local = ValueKey('local'),
          online = ValueKey('online');
      await t.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: GuideMapHost(
            fallback: const SizedBox(key: trace),
            builder: (_, fail) {
              failOnline = fail;
              return const SizedBox(key: online);
            },
            recovery: GuideMapHost(
              key: const ValueKey('pack'),
              retry: false,
              fallback: const SizedBox(key: trace),
              builder: (ready, fail) {
                readyLocal = ready;
                failLocal = fail;
                return const SizedBox(key: local);
              },
            ),
          ),
        ),
      );
      expect(find.byKey(local), findsNothing);
      failOnline();
      await t.pump();
      expect(find.byKey(online), findsNothing);
      readyLocal();
      await t.pump(const Duration(seconds: 10));
      expect(find.byKey(online), findsOneWidget);
      expect(find.byKey(local), findsOneWidget);
      expect(find.byKey(trace), findsNothing);
      failOnline();
      failLocal();
      await t.pump(const Duration(seconds: 15));
      expect(find.byKey(local), findsNothing);
      expect(find.byKey(trace), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
}
