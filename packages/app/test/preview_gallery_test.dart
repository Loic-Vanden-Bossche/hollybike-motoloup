import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:material_ui/material_ui.dart';

import 'preview_basemap_test.dart' show route, source, tile;

const _size = Size.square(100);

void main() {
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
