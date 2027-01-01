import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/navigation/guide_canvas.dart';
import 'package:hollybike/journey/navigation/guide_map.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'guide_conditions_test.dart' show TestBulletin;
import 'guide_dashboard_test.dart' show Pending;
import 'navigation_test.dart' show journey, p;

class _Gps extends GeolocatorPlatform {
  final fixes = StreamController<Position>.broadcast(sync: true);
  var enabled = true, settings = 0, permissions = 0, streams = 0;
  var permission = LocationPermission.whileInUse;
  late final answer = Completer<LocationPermission>();

  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<bool> openLocationSettings() async {
    settings++;
    return true;
  }

  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() {
    permissions++;
    return answer.future;
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    streams++;
    return fixes.stream;
  }

  void sample(
    int north, {
    int east = 0,
    int age = 0,
    double speed = 0,
    double accuracy = 4,
  }) {
    final point = p(east, north);
    fixes.add(
      Position(
        latitude: point.y,
        longitude: point.x,
        timestamp: DateTime.now().subtract(Duration(seconds: age)),
        accuracy: accuracy,
        altitude: 0,
        altitudeAccuracy: 1,
        heading: 0,
        headingAccuracy: 1,
        speed: speed,
        speedAccuracy: .2,
      ),
    );
  }
}

class _Router extends TestBulletin {
  _Router() : super(null);
  final response = Completer<Map<String, dynamic>>();
  @override
  Future<Map<String, dynamic>> route(Map request) {
    requests++;
    return response.future;
  }
}

Future<void> _open(
  WidgetTester t, {
  RoadbookService Function()? router,
  bool online = false,
}) async {
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await t.pumpWidget(
    MaterialApp(
      theme: HollyTheme.light,
      home: GuidancePage(
        title: 'Les Bauges',
        route: journey().original,
        onlineMap: online,
        conditions: online ? Pending.new : null,
        router: router,
      ),
    ),
  );
  await t.pump();
  await t.pump();
}

Future<void> _sleep(WidgetTester t) async {
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await t.pump();
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await t.pump();
  await t.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late _Gps gps;
  setUp(() {
    final original = GeolocatorPlatform.instance;
    gps = _Gps();
    GeolocatorPlatform.instance = gps;
    addTearDown(() async {
      GeolocatorPlatform.instance = original;
      if (!gps.fixes.isClosed) await gps.fixes.close();
    });
  });

  testWidgets(
    'solo guidance keeps club colors in both modes, including details and exit',
    (t) async {
      const club = Association(
        id: 8,
        name: 'Les virées',
        status: 'Enabled',
        effect: ClubEffect.chrome,
        day: {'accent': '#445467', 'action': '#535f70'},
        night: {'accent': '#939ca7', 'action': '#939aa5'},
      );
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      final key = GlobalKey();
      final traffic = Pending();
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.forClub(Brightness.light, club),
          debugShowCheckedModeBanner: false,
          home: ClubScope(
            club: club,
            child: RepaintBoundary(
              key: key,
              child: GuidancePage(
                identity: const {'solo': 'balade'},
                title: 'Balade personnelle',
                route: journey().original,
                onlineMap: true,
                router: _Router.new,
                conditions: () => traffic,
              ),
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump();
      traffic.response.completeError(TimeoutException('Trafic indisponible'));
      gps.sample(0, east: 23);
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      for (final mode in [Brightness.light, Brightness.dark]) {
        final colors = HollyTheme.forClub(mode, club).colorScheme;
        expect(
          t.widget<GuideMap>(find.byType(GuideMap)).clubColors?.secondary,
          colors.secondary,
        );
        expect(
          t.widget<GuideCanvas>(find.byType(GuideCanvas)).clubColors?.secondary,
          colors.secondary,
        );
        expect(
          t.widget<Text>(find.text('km/h')).style?.color,
          colors.secondary,
        );
        expect(
          t.widget<Text>(find.text('Rejoindre le départ')).style?.color,
          colors.onCopper,
        );
        expect(t.widget<Text>(find.text('± 4 m')).style?.color, colors.copper);
        expect(find.text('Trafic indisponible'), findsOneWidget);
        await capture(t, key, 'ride-club-${mode.name}');
        if (mode == Brightness.light) {
          await t.tap(find.byTooltip('Mode nuit'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));
        }
      }
      final night = HollyTheme.forClub(Brightness.dark, club).colorScheme;
      await t.tap(find.text('Trajet'));
      await t.pump();
      expect(
        Theme.of(t.element(find.text('Mon trajet'))).colorScheme.primary,
        night.primary,
      );
      await t.tap(find.byTooltip('Retour au guidage'));
      await t.pump();
      await t.tap(find.byTooltip('Quitter le guidage'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(
        Theme.of(t.element(find.text('Quitter le guidage ?')))
            .colorScheme
            .copper,
        night.copper,
      );
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'service disabled opens settings only on retry and recovers after resume',
    (t) async {
      gps.enabled = false;
      await _open(t);
      expect(find.text('GPS désactivé'), findsOneWidget);
      expect(gps.settings, 0);
      await t.tap(find.text('Réessayer'));
      await t.pump();
      expect(gps.settings, 1);
      gps.enabled = true;
      await _sleep(t);
      expect(gps.streams, 1);
      gps.sample(70);
      await t.pump();
      expect(find.text('Tournez à droite'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      expect(gps.fixes.hasListener, isFalse);
    },
  );

  testWidgets(
    'one permission dialog survives Android pauses and a denial is not a prompt loop',
    (t) async {
      gps.permission = LocationPermission.denied;
      await _open(t);
      expect(gps.permissions, 1);
      await _sleep(t);
      expect(gps.streams, 0);
      gps.answer.complete(LocationPermission.denied);
      await t.pump();
      await t.pump();
      expect(find.text('Localisation non autorisée'), findsOneWidget);
      await _sleep(t);
      expect(gps.permissions, 1);
      gps.permission = LocationPermission.whileInUse;
      await _sleep(t);
      expect(gps.streams, 1);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'first fix timeout, invalid samples and recovery never reuse stale instructions',
    (t) async {
      await _open(t);
      await t.pump(const Duration(seconds: 19));
      expect(find.text('Signal GPS indisponible'), findsOneWidget);
      gps.sample(60, accuracy: 80);
      await t.pump();
      expect(find.text('GPS imprécis'), findsOneWidget);
      gps.sample(100, speed: 14, age: 2);
      await t.pump();
      expect(find.text('D 912'), findsOneWidget);
      await _sleep(t);
      expect(find.text('Consignes en attente'), findsOneWidget);
      expect(find.text('D 912'), findsNothing);
      expect(find.text('Trajet'), findsNothing);
      gps.sample(130, speed: 14);
      await t.pump();
      expect(find.text('D 912'), findsOneWidget);
      unawaited(gps.fixes.close());
      await t.pump();
      expect(find.text('Enregistrement interrompu'), findsOneWidget);
      expect(find.text('D 912'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('moving closes return consent before any position is sent', (
    t,
  ) async {
    final router = _Router();
    await _open(t, router: () => router);
    gps.sample(70, age: 9);
    await t.pump();
    await t.tap(find.byTooltip('Retour au tracé'));
    await t.pumpAndSettle();
    expect(find.text('Activer'), findsOneWidget);
    gps.sample(80, age: 8, speed: 10);
    await t.pumpAndSettle();
    expect(find.text('Activer'), findsNothing);
    gps.sample(90, east: 90, age: 6);
    gps.sample(100, east: 120, age: 4);
    gps.sample(110, east: 140, age: 2);
    await t.pump();
    expect(router.requests, 0);
    expect(t.widget<GuidePanel>(find.byType(GuidePanel)).recalculate, isFalse);
    await t.pumpWidget(const SizedBox());
  });

  for (final pause in [true, false]) {
    testWidgets(
      'a pending return is cancelled on ${pause ? "pause" : "spontaneous return"}',
      (t) async {
        final router = _Router();
        await _open(t, router: () => router);
        expect(find.text('Désactivé'), findsOneWidget);
        await t.tap(find.byTooltip('Retour au tracé'));
        await t.pumpAndSettle();
        expect(find.textContaining('connexion'), findsOneWidget);
        await t.tap(find.text('Activer'));
        await t.pumpAndSettle();
        expect(find.text('Auto'), findsOneWidget);
        expect(router.requests, 0);
        gps.sample(80, age: 8);
        gps.sample(90, east: 90, age: 6);
        gps.sample(100, east: 120, age: 4);
        gps.sample(110, east: 140, age: 2);
        await t.pump();
        expect(router.requests, 1);
        expect(find.text('Calcul de la liaison'), findsOneWidget);
        if (pause) {
          await _sleep(t);
        } else {
          gps.sample(120);
          await t.pump();
        }
        expect(router.closed, isTrue);
        router.response.complete({
          'shape': [p(140, 110).coordinates, p(80, 300).coordinates],
        });
        await t.pump();
        expect(find.text('LIAISON'), findsNothing);
        expect(find.text('Calcul de la liaison'), findsNothing);
        expect(
          t.widget<GuidePanel>(find.byType(GuidePanel)).session.pending,
          isNull,
        );
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'starting midway cancels an outstanding bulletin for the wrong section',
    (t) async {
      final requests = <Pending>[];
      final route = GuideRoute.read({
        'points': [
          [...p(0, 0).coordinates, 0],
          [...p(0, 50000).coordinates, 50000],
        ],
      });
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpWidget(
        MaterialApp(
          home: GuidancePage(
            title: 'Grande traversée',
            route: route,
            conditions: () {
              final source = Pending();
              requests.add(source);
              return source;
            },
          ),
        ),
      );
      await t.pump();
      expect(requests, hasLength(1));
      gps.sample(35000, age: 2);
      await t.pump();
      expect(requests, hasLength(2));
      expect(requests.first.closed, isTrue);
      expect(requests.last.weatherRequested, isFalse);
      gps.sample(35020, age: 1);
      await t.pump();
      expect(requests, hasLength(2));
      await t.pumpWidget(const SizedBox());
      expect(requests.last.closed, isTrue);
    },
  );

  testWidgets(
    'the local map status survives opening details and clears on recovery',
    (t) async {
      await _open(t, online: true);
      gps.sample(100);
      await t.pump();
      final map = t.widget<GuideMap>(find.byType(GuideMap));
      map.onMapUnavailable!(true);
      await t.pump();
      expect(find.text('TRACÉ LOCAL'), findsOneWidget);
      expect(find.text('Tournez à droite'), findsOneWidget);
      await t.tap(find.text('Trajet'));
      await t.pump();
      expect(find.textContaining('Fond de carte indisponible'), findsOneWidget);
      await t.tap(find.byTooltip('Retour au guidage'));
      await t.pump();
      map.onMapUnavailable!(false);
      await t.pump();
      expect(find.text('TRACÉ LOCAL'), findsNothing);
      expect(find.text('Tournez à droite'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'an audio failure preserves the visual instruction and permits retry',
    (t) async {
      const channel = MethodChannel('com.hollybike/guidance');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var allow = false;
      final speech = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'prepare') return true;
        if (call.method == 'speak') {
          speech.add(call.arguments as String);
          return allow;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await _open(t);
      gps.sample(270);
      await t.pump();
      await t.tap(find.byTooltip('Activer la voix'));
      await t.pump();
      await t.pump();
      expect(find.text('Tournez à droite'), findsOneWidget);
      expect(find.textContaining('Sortie audio indisponible'), findsOneWidget);
      allow = true;
      await t.tap(find.byTooltip('Activer la voix'));
      await t.pump();
      expect(speech.last, contains('D 912'));
      await t.pumpWidget(const SizedBox());
    },
  );
}
