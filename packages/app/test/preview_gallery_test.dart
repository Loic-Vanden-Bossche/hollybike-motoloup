import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/preview/preview_cache.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'preview_basemap_test.dart' show route, source, tile;
import 'preview_test_store.dart';

const _size = Size.square(100);

void main() {
  testWidgets('Custom maps bypass stale thumbnails of the same brightness', (
    t,
  ) async {
    final store = TestPreviewStore()..install();
    store.seed(PreviewCache.key('ride', true));
    final misses = <String>[];
    Widget gallery(String accent) => MaterialApp(
      theme: HollyTheme.club(Brightness.light, {'accent': accent}),
      themeAnimationDuration: Duration.zero,
      home: SavedPreview(
        identity: 'ride',
        placeholder: const Icon(Icons.map_outlined),
        builder: (key) {
          misses.add(key);
          return const SizedBox();
        },
      ),
    );
    await t.pumpWidget(gallery('#420080'));
    await t.pumpAndSettle();
    expect(misses, isNotEmpty);
    final first = misses.last;
    expect(first, isNot(PreviewCache.key('ride', true)));
    await t.pumpWidget(gallery('#842011'));
    await t.pumpAndSettle();
    expect(misses.last, isNot(first));
  });

  testWidgets(
    'Sketch stays visible during the fade. RAM skips it, disk bypasses GPS and tiles after restart',
    (t) async {
      final store = TestPreviewStore()..install();
      var requests = 0;
      var builds = 0;
      final tiles = PreviewTiles(
        fetch: (url, _) async {
          requests++;
          return url.path == '/planet' ? source(url.host) : tile();
        },
      );
      await t.runAsync(() => tiles.warm(route, _size, compact: true));
      final warm = requests;
      Widget gallery({bool reduced = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Center(
            child: SizedBox.fromSize(
              size: _size,
              child: SavedPreview(
                identity: 'private-a',
                placeholder: const Icon(Icons.map_outlined),
                builder: (key) {
                  builds++;
                  return RoutePreview(
                    lines: route,
                    compact: true,
                    tiles: tiles,
                    cacheKey: key,
                  );
                },
              ),
            ),
          ),
        ),
      );
      Finder inside(Type type) => find.descendant(
        of: find.byType(SavedPreview),
        matching: find.byType(type),
      );
      await t.pumpWidget(gallery());
      for (int i = 0; i < 50 && inside(RawImage).evaluate().isEmpty; i++) {
        await t.pump();
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 4)),
        );
      }
      expect(inside(RawImage), findsOneWidget);
      expect(inside(CustomPaint), findsOneWidget);
      await t.pump(const Duration(milliseconds: 90));
      expect(
        t.widget<Opacity>(inside(Opacity)).opacity,
        inExclusiveRange(0, 1),
      );
      await t.pumpAndSettle();
      expect(inside(CustomPaint), findsNothing);
      expect(store.writes, 1);
      expect(store.reads, hasLength(1));
      final first = builds;
      expect(first, greaterThan(0));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(gallery());
      expect(inside(RawImage), findsOneWidget);
      expect(inside(Opacity), findsNothing);
      expect(store.reads, hasLength(1));

      for (final reduced in [false, true]) {
        await t.pumpWidget(const SizedBox.shrink());
        t.binding.handleMemoryPressure();
        PreviewCache.shared = PreviewCache(disk: store);
        await t.pumpWidget(gallery(reduced: reduced));
        await t.pump();
        expect(inside(RawImage), findsOneWidget);
        expect(inside(Opacity), reduced ? findsNothing : findsOneWidget);
        await t.pumpAndSettle();
        expect(find.byIcon(Icons.map_outlined), findsNothing);
        expect(inside(RoutePreview), findsNothing);
      }
      expect(store.reads, hasLength(3));
      expect(store.writes, 1);
      expect(requests, warm);
      expect(builds, first);
      await t.pumpWidget(const SizedBox.shrink());
      await PreviewCache.shared.forget('private-a');
      expect(store.images, isEmpty);
      expect(
        PreviewCache.shared.peek(PreviewCache.key('private-a', true)),
        isNull,
      );
    },
  );

  testWidgets(
    'Hidden lists defer reads and a resumed tab never replays the fade',
    (t) async {
      final store = TestPreviewStore()..install();
      store.seed(PreviewCache.key('cached', true));
      Widget tab(bool active) => MaterialApp(
        home: TickerMode(
          enabled: active,
          child: Center(
            child: SizedBox.fromSize(
              size: _size,
              child: SavedPreview(
                identity: 'cached',
                placeholder: const Icon(Icons.map_outlined),
                builder: (_) => fail('The stored thumbnail needs no GPS data'),
              ),
            ),
          ),
        ),
      );
      await t.pumpWidget(tab(false));
      await t.pump();
      expect(store.reads, isEmpty);
      await t.pumpWidget(tab(true));
      await t.pump();
      expect(find.byIcon(Icons.map_outlined), findsOneWidget);
      await t.pump(const Duration(milliseconds: 45));
      await t.pumpWidget(tab(false));
      await t.pumpWidget(tab(true));
      expect(find.byIcon(Icons.map_outlined), findsNothing);
      expect(store.reads, hasLength(1));
    },
  );

  testWidgets(
    'List reuses the actual bitmap across rows and discards it on memory pressure',
    (t) async {
      var requests = 0;
      final cache = PreviewTiles(
        fetch: (url, _) async {
          requests++;
          return url.path == '/planet' ? source(url.host) : tile();
        },
      );
      await t.runAsync(() => cache.warm(route, _size, compact: true));
      final warm = requests;
      Widget gallery({bool visible = true, bool dark = false}) {
        return MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: PreviewGallery(
            child: Center(
              child: visible
                  ? SizedBox.fromSize(
                      size: _size,
                      child: RoutePreview(
                        lines: route,
                        compact: true,
                        tiles: cache,
                      ),
                    )
                  : null,
            ),
          ),
        );
      }

      final raster = find.descendant(
        of: find.byType(RoutePreview),
        matching: find.byType(RawImage),
      );
      Future<void> waitForRaster() async {
        for (int i = 0; i < 30 && raster.evaluate().isEmpty; i++) {
          await t.pump();
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 4)),
          );
        }
        expect(raster, findsOneWidget);
      }

      await t.pumpWidget(gallery());
      await waitForRaster();
      final bitmap = t.widget<RawImage>(raster).image!.clone();
      addTearDown(bitmap.dispose);
      await t.pumpWidget(gallery(visible: false));
      await t.pumpWidget(gallery());
      expect(t.widget<RawImage>(raster).image!.isCloneOf(bitmap), isTrue);
      await t.pumpWidget(gallery(dark: true));
      await waitForRaster();
      expect(t.widget<RawImage>(raster).image!.isCloneOf(bitmap), isFalse);
      await t.pumpWidget(gallery(visible: false));
      t.binding.handleMemoryPressure();
      await t.pumpWidget(gallery());
      expect(raster, findsNothing);
      await waitForRaster();
      expect(t.widget<RawImage>(raster).image!.isCloneOf(bitmap), isFalse);
      expect(requests, warm);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'A thumbnail crossed during a drag does no tile work until idle',
    (t) async {
      var requests = 0;
      final cache = PreviewTiles(
        fetch: (uri, _) async {
          requests++;
          throw const FormatException('unavailable');
        },
      );
      final position = ScrollController();
      addTearDown(position.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: PreviewGallery(
            child: ListView.builder(
              controller: position,
              itemExtent: 100,
              itemCount: 40,
              itemBuilder: (_, i) => i == 12
                  ? Center(
                      child: SizedBox.fromSize(
                        size: _size,
                        child: RoutePreview(
                          lines: route,
                          compact: true,
                          tiles: cache,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      );
      final gesture = await t.startGesture(const Offset(50, 550));
      await gesture.moveBy(const Offset(0, -900));
      await t.pump();
      expect(find.byType(RoutePreview), findsOneWidget);
      expect(position.position.isScrollingNotifier.value, isTrue);
      expect(requests, 0);
      await gesture.up();
      await t.pumpAndSettle();
      expect(requests, 1);
      expect(find.byType(RoutePreview), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'A disposed row never starts its tiles after the source resolves',
    (t) async {
      final template = Completer<Uint8List>();
      final paths = <String>[];
      final cache = PreviewTiles(
        fetch: (url, _) async {
          paths.add(url.path);
          return template.future;
        },
      );
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox.fromSize(
              size: _size,
              child: RoutePreview(lines: route, compact: true, tiles: cache),
            ),
          ),
        ),
      );
      expect(paths, ['/planet']);
      await t.pumpWidget(const SizedBox.shrink());
      template.complete(source('tiles.openfreemap.org'));
      await t.pumpAndSettle();
      expect(paths, ['/planet']);
      expect(t.takeException(), isNull);
    },
  );
}
