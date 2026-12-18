import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/user_journey/screens/user_journey_map/journey_sketch.dart';
import 'package:material_ui/material_ui.dart';

class _WebPlatform extends InAppWebViewPlatform {
  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _View(params);

  @override
  PlatformAssetsPathHandler createPlatformAssetsPathHandler(
    PlatformAssetsPathHandlerCreationParams params,
  ) => _Assets(params);
}

class _Assets extends PlatformAssetsPathHandler {
  _Assets(super.params) : super.implementation();

  @override
  late final PlatformPathHandlerEvents? eventHandler;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _View extends PlatformInAppWebViewWidget {
  _View(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
  @override
  void dispose() {}
  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!(controller) as T;
}

class _Controller extends PlatformInAppWebViewController {
  _Controller(int id)
    : super.implementation(
        PlatformInAppWebViewControllerCreationParams(id: id),
      );

  final scripts = <String>[];
  bool ready = false;
  final opening = Completer<bool>();

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    scripts.add(source);
    if (source.startsWith('openRide(')) return opening.future;
    return source == 'ready' ? ready : true;
  }
}

void main() {
  setUpAll(() => InAppWebViewPlatform.instance = _WebPlatform());

  testWidgets(
    'Android wraps the same WebView separately for creation and load',
    (tester) async {
      var ready = 0, failures = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: RideMap(
            title: 'Balade',
            fileUrl: null,
            event: true,
            onReady: () => ready++,
            onFallback: () => failures++,
          ),
        ),
      );
      final params = tester
          .widget<InAppWebView>(find.byType(InAppWebView))
          .platform
          .params;
      final url = params.initialUrlRequest!.url;
      final native = _Controller(1)..opening.complete(true);
      final created = params.controllerFromPlatform!(native);
      final loaded = params.controllerFromPlatform!(native);
      expect(identical(created, loaded), isFalse);
      params.onWebViewCreated!(created);
      params.onLoadStop!(loaded, url);
      await tester.pump();
      expect(
        native.scripts,
        isNotEmpty,
        reason: 'The map should start on load',
      );
      expect(native.scripts.first, startsWith('openRide('));
      expect(native.scripts.last, 'ready');
      native.ready = true;
      await tester.pump(const Duration(milliseconds: 120));
      params.onLoadStop!(loaded, url);
      await tester.pump(const Duration(seconds: 23));
      expect(
        native.scripts.where((s) => s.startsWith('openRide(')),
        hasLength(1),
      );
      expect(native.scripts.last, startsWith('syncEvent('));
      expect((ready, failures), (1, 0));
      expect(find.byType(JourneySketch), findsNothing);
    },
  );

  testWidgets('Retry ignores late callbacks from the previous map', (
    tester,
  ) async {
    var ready = 0, failures = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RideMap(
            title: 'Relecture',
            fileUrl: null,
            onReady: () => ready++,
            onFallback: () => failures++,
          ),
        ),
      ),
    );
    PlatformInAppWebViewWidgetCreationParams view() =>
        tester.widget<InAppWebView>(find.byType(InAppWebView)).platform.params;

    final first = view();
    final previous = _Controller(1);
    final stale = first.controllerFromPlatform!(previous);
    final url = first.initialUrlRequest!.url;
    first.onWebViewCreated!(first.controllerFromPlatform!(previous));
    first.onLoadStop!(stale, url);
    await tester.pump();
    expect(previous.scripts.single, startsWith('openRide('));
    await tester.pump(const Duration(seconds: 23));
    await tester.pumpAndSettle();
    expect(find.byType(JourneySketch), findsOneWidget);
    await tester.tap(find.textContaining('Réessayer'));
    await tester.pump();

    final second = view();
    final current = _Controller(2)..ready = true;
    second.onWebViewCreated!(second.controllerFromPlatform!(current));
    first.onLoadStop!(stale, url);
    second.onLoadStop!(second.controllerFromPlatform!(current), url);
    previous.opening.complete(false);
    await tester.pump();
    first.onConsoleMessage!(
      stale,
      ConsoleMessage(message: 'ride-context-lost'),
    );
    current.opening.complete(true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 23));
    expect(current.scripts.first, startsWith('openRide('));
    expect(current.scripts.last, 'ready');
    expect((ready, failures), (1, 1));
    expect(find.byType(JourneySketch), findsNothing);
  });
}
