import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/user_journey/screens/user_journey_map/journey_sketch.dart';
import 'package:hollybike/profile/rider/rider_map.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/profile/rider/logbook.dart';
import 'package:intl/date_symbol_data_local.dart';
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
  testWidgets(
    'Mes routes · indices locaux, changement de tracé et reprise après perte WebGL',
    (t) async {
      await initializeDateFormatting('fr_FR');
      final book = Logbook.fromJson({
        'owner': 1,
        'bikes': [],
        'companions': 0,
        'records': [
          {'id': 76543, 'title': 'Première étape', 'date': 100},
          {'id': -91234, 'title': 'Balade privée', 'date': 50},
        ],
      });
      const leg = [(5.9, 45.55), (5.91, 45.57)];
      await t.pumpWidget(
        MaterialApp(
          home: RiderMap(
            book: book,
            atlas: const RiderAtlas(
              departmentTones: {'Savoie': 3},
              departmentPolygons:
                  '[["Savoie",[[59000,455500,1000,0,0,1000,-1000,-1000]]]]',
              visits: {
                (kind: PlaceKind.department, name: 'Savoie', point: null): {
                  76543,
                },
              },
              traces: {
                76543: [leg, leg],
                -91234: [leg],
              },
            ),
          ),
        ),
      );
      PlatformInAppWebViewWidgetCreationParams view() =>
          t.widget<InAppWebView>(find.byType(InAppWebView)).platform.params;
      expect(find.byType(AtlasSketch), findsOneWidget);
      expect(find.byType(InAppWebView), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await t.tap(find.byTooltip('Détails des routes'));
      await t.pump();
      final initial = view();
      final native = _Controller(40);
      final web = initial.controllerFromPlatform!(native);
      initial.onLoadStop!(web, initial.initialUrlRequest!.url);
      await t.pump();
      // Three disconnected legs, one bridge call, then open the atlas.
      expect(native.scripts, hasLength(2));
      final batch = native.scripts.first;
      expect(batch, startsWith('resetRides();'));
      expect('addRide(0,'.allMatches(batch), hasLength(2));
      expect('addRide(1,'.allMatches(batch), hasLength(1));
      expect(native.scripts.join(), isNot(contains('91234')));
      expect(native.scripts.join(), isNot(contains('Balade privée')));
      final opening = native.scripts.singleWhere(
        (s) => s.startsWith('openRides('),
      );
      expect(opening, contains('"tones":{"Savoie":3}'));
      expect(opening, contains('"visits":[["Savoie"],[]]'));
      expect(opening, contains('["Savoie",[[59000,455500'));
      expect(opening, contains('"trail":"#005950"'));
      final viewer = t.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      viewer.transformationController!.value = Matrix4.identity()
        ..translateByDouble(-30, -40, 0, 1)
        ..scaleByDouble(2, 2, 1, 1);
      void send(String msg) =>
          initial.onConsoleMessage!(web, ConsoleMessage(message: msg));
      send('rider:ready');
      expect(native.scripts.last, 'showRide(null,[2.0,-30.0,-40.0])');
      send('rider:select:999');
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(AtlasSketch), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.byType(AtlasSketch), findsNothing);
      expect(find.text('Choisir un trajet'), findsOneWidget);
      send('rider:select:1');
      await t.pumpAndSettle();
      expect(find.text('Balade privée'), findsOneWidget);
      expect(native.scripts.last, 'showRide(1)');
      send('rider:failed');
      await t.pumpAndSettle();
      expect(t.widget<AtlasSketch>(find.byType(AtlasSketch)).recording, -91234);
      await t.tap(find.text('Recharger le fond de carte'));
      await t.pump();
      final retry = view();
      final next = _Controller(41);
      final fresh = retry.controllerFromPlatform!(next);
      retry.onLoadStop!(fresh, retry.initialUrlRequest!.url);
      await t.pump();
      send('rider:failed');
      retry.onConsoleMessage!(fresh, ConsoleMessage(message: 'rider:ready'));
      await t.pumpAndSettle();
      expect(find.byType(AtlasSketch), findsNothing);
      expect(next.scripts.last, 'showRide(1)');
      await t.tap(find.byTooltip('Trajet précédent'));
      await t.pumpAndSettle();
      expect(next.scripts.last, 'showRide(0)');
      expect(
        next.scripts.where((e) => e.startsWith('openRides(')),
        hasLength(1),
      );
    },
  );
}
