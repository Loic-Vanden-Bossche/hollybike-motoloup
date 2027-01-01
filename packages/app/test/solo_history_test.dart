import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show DioException, InterceptorsWrapper;
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/journey/preview/preview_cache.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/rider/rider_service.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/solo/solo_detail.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/solo/solo_trace.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user_journey/widgets/ride_history_tile.dart';
import 'package:material_ui/material_ui.dart';

import 'club_presets.dart';
import 'event/visual_helpers.dart';
import 'preview_test_store.dart';

class _Account extends Fake implements AuthPersistence {
  AuthSession? active = AuthSession(
    host: 'https://test.invalid',
    email: 'rider@test.invalid',
    deviceId: 'demo',
    token: '',
    refreshToken: '',
  );
  @override
  Future<AuthSession?> get currentSession async => active;
  @override
  Future<AuthSession?> find(SessionKey key) async => active;
  @override
  Future<AuthSession> fresh(AuthSession session) async => session;
}

class _Ride extends Fake implements SoloRide {
  _Ride(this.index, {this.owner = 7, this.missing = false});
  final int index;
  final bool missing;
  @override
  int get id => date.microsecondsSinceEpoch;
  @override
  Map<String, dynamic> get record => {
    'id': -id,
    'date': date.millisecondsSinceEpoch,
    'title': name,
    'meters': meters,
    'seconds': seconds,
    'ascent': ascent,
  };
  int reads = 0;
  @override
  String get previewIdentity => 'test-$owner-$index';
  @override
  final int owner;
  @override
  bool get saved => true;
  @override
  String get name => switch (index) {
    0 => 'Par le col du Chat',
    1 => 'Quais de Seine',
    _ => 'Trajet $index',
  };
  @override
  SoloMode get mode => SoloMode.values[index % 3];
  @override
  DateTime get date =>
      DateTime(2026, 12, 19, 10, 4).subtract(Duration(days: index));
  @override
  int get meters => index == 0 ? 43700 : 85;
  @override
  int get seconds => index == 0 ? 4982 : 43;
  @override
  int get ascent => index == 0 ? 501 : 0;
  @override
  List<File> get photos => index == 0 ? [File('demo')] : [];
  @override
  PreviewLines? get cachedPreview => null;
  @override
  Future<Map<String, dynamic>> outline() async => {
    'id': -id,
    'lines': await preview(),
  };
  @override
  Future<PreviewLines> preview() async {
    reads++;
    if (missing) throw const FormatException();
    return const [
      [
        [6.0, 45.10],
        [6.02, 45.04],
        [6.06, 45.08],
        [6.09, 45.03],
        [6.13, 45.05],
      ],
    ];
  }
}

Future<SoloRide> _savedRide(Directory root, int count) async {
  final id = DateTime(2026, 12, 20, 9).microsecondsSinceEpoch;
  await File('${root.path}/ride.json').writeAsString(
    jsonEncode({
      'id': id,
      'owner': 7,
      'name': 'Lac du Bourget',
      'mode': 'loop',
      'meters': 11200,
      'seconds': 1600,
      'ascent': 90,
      'saved': true,
      'breaks': [count ~/ 2],
    }),
  );
  final raw = StringBuffer('{}\n');
  for (int i = 0; i < count; i++) {
    raw.writeln('[${i * 2000},${600000 + i},4510000,0,50,1000]');
  }
  await File('${root.path}/track.open').writeAsString(raw.toString());
  return SoloRide.read(root);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late TestPreviewStore store;
  setUp(() {
    store = TestPreviewStore()..install();
  });
  late OfflineLibrary library;
  late Directory root;
  late PreviewTiles previous;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('hollybike-private-history-');
    library = OfflineLibrary(
      api: (_, [data]) => fail('Unexpected synchronization'),
      live: () async => false,
      directory: () async => root,
    );
    previous = PreviewTiles.shared;
    PreviewTiles.shared = PreviewTiles(
      fetch: (_, _) async => throw const SocketException('No network'),
    );
  });
  tearDown(() async {
    library.dispose();
    PreviewTiles.shared = previous;
    await root.delete(recursive: true);
  });

  Future<GlobalKey> render(
    WidgetTester t, {
    double width = 390,
    double scale = 1,
    bool dark = false,
    ThemeData? theme,
    Widget? page,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 800);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        theme: theme ?? (dark ? HollyTheme.dark : HollyTheme.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: RepaintBoundary(key: key, child: child),
        ),
        home: page ?? SoloPage(library: library, owner: 7, history: true),
      ),
    );
    await t.pumpAndSettle();
    return key;
  }

  const steel = Association(
    id: 8,
    name: 'Les cols du lac',
    status: 'active',
    day: {'accent': '#445467', 'action': '#535f70'},
    night: {'accent': '#939ca7', 'action': '#939aa5'},
    effect: ClubEffect.chrome,
  );
  for (final mode in Brightness.values) {
    for (final name in ['virage', ...clubPresets.keys]) {
      testWidgets('Palette · $name · ${mode.name}', (t) async {
        final club = name == 'virage' ? null : presetClub(name);
        final theme = HollyTheme.forClub(mode, club);
        final planner = OfflineLibrary(
          session: _Account().active!.key,
          api: (_, [data]) => fail('Unexpected synchronization'),
          live: () async => false,
          directory: () async => root,
        );
        addTearDown(planner.dispose);
        final key = await render(
          t,
          theme: theme,
          page: SoloPage(library: planner, owner: 7),
        );
        expect(theme.colorScheme.isClub, name != 'virage');
        expect(find.text('Rouler en mode Ride'), findsOneWidget);
        await capture(t, key, '$name-${mode.name}');
        await t.tap(find.text('Destination'));
        await t.pumpAndSettle();
        if (club != null) {
          expect(
            t.widget<Text>(find.text('Destination')).style?.color,
            theme.colorScheme.onSecondary,
          );
        }
        expect(t.takeException(), isNull);
      });
    }
    testWidgets('Club · choix du mode de balade · ${mode.name}', (t) async {
      final planner = OfflineLibrary(
        session: _Account().active!.key,
        api: (_, [data]) => fail('Unexpected synchronization'),
        live: () async => false,
        directory: () async => root,
      );
      addTearDown(planner.dispose);
      final theme = HollyTheme.forClub(mode, steel);
      final key = await render(
        t,
        theme: theme,
        page: SoloPage(library: planner, owner: 7),
      );
      final moto = t.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Moto'),
      );
      expect(moto.selected, isTrue);
      expect(moto.onSelected, isNotNull);
      void selected(String label) {
        expect(
          t.widget<Text>(find.text(label)).style?.color,
          theme.colorScheme.onSecondary,
        );
        expect(
          t
              .widgetList<Material>(
                find.ancestor(
                  of: find.text(label),
                  matching: find.byType(Material),
                ),
              )
              .first
              .color,
          theme.colorScheme.secondary,
        );
      }

      selected('Libre');
      await capture(t, key, 'depart-${mode.name}');
      await t.tap(find.text('Destination'));
      await t.pumpAndSettle();
      selected('Destination');
      await capture(t, key, 'destination-${mode.name}');
      expect(t.takeException(), isNull);
    });

    testWidgets('Club · carnet et bilan · ${mode.name}', (t) async {
      final ride = await t.runAsync(() => _savedRide(root, 100));
      library.soloRides.addAll([ride!, _Ride(0)]);
      await t.runAsync(ride.preview);
      final theme = HollyTheme.forClub(mode, steel);
      final key = await render(t, theme: theme);
      expect(
        t.widget<Text>(find.text('54,9 km')).style?.color,
        theme.colorScheme.secondary,
      );
      await capture(t, key, 'carnet-${mode.name}');
      await t.tap(find.text(ride.name));
      await t.pumpAndSettle();
      for (
        var i = 0;
        i < 120 && find.text('Bilan moto').evaluate().isEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await t.pump();
      }
      await t.pumpAndSettle();
      expect(find.text('Bilan moto'), findsOneWidget);
      expect(
        t.widget<Text>(find.text('11,2 km')).style?.color,
        theme.colorScheme.secondary,
      );
      await capture(t, key, 'balade-${mode.name}');
      expect(t.takeException(), isNull);
    });
  }

  test(
    'Le compte vérifié conserve ses tracés privés quand le club ne répond pas',
    () async {
      final auth = _Account();
      final session = auth.active!.key;
      final local = OfflineLibrary(
        session: session,
        api: (_, [data]) => fail('Unexpected synchronization'),
        live: () async => false,
        directory: () async => Directory('${root.path}/session'),
      );
      addTearDown(local.dispose);
      await local.restore();
      final client = DioClient(authPersistence: auth);
      final requests = <String>[];
      client.addInterceptor(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add('${options.uri.path}?${options.uri.query}');
            handler.reject(DioException(requestOptions: options));
          },
        ),
      );
      final service = RiderService(client, session, 7, library: local);
      addTearDown(service.close);
      expect(service.verifiedLibrary, isNull);
      expect(await local.bindProfile(7), isTrue);
      final own = _Ride(1), other = _Ride(2, owner: 8);
      local.soloRides.addAll([own, other]);
      expect((await service.localBook()).records.single.id, -own.id);
      final traces = await service.outlines([-own.id, -other.id, 49]);
      expect(traces.single['id'], -own.id);
      expect(other.reads, 0);
      expect(requests, ['/api/rider/outlines?ids=49']);
      auth.active = null;
      await expectLater(service.localBook(), throwsStateError);
      await expectLater(service.outlines([-own.id]), throwsStateError);
    },
  );

  test('Overview reads one immutable sample per ride and preserves breaks and the full recording', () async {
    final ride = await _savedRide(root, 16000);
    final read = ride.preview();
    expect(ride.preview(), same(read));
    final lines = await read;
    expect((await ride.outline())['lines'], same(lines));
    expect(lines, hasLength(2));
    expect(lines.expand((line) => line).length, lessThanOrEqualTo(604));
    expect(lines.first.last.first, 6.07999);
    expect(lines.last.first.first, 6.08);
    expect(lines.last.last.first, 6.15999);
    expect(() => lines.first.first[0] = 0, throwsUnsupportedError);
    expect(await ride.trace(), hasLength(16000));
  });

  testWidgets(
    'Only this account appears. The empty journal starts a new ride',
    (t) async {
      final other = _Ride(0, owner: 8);
      library.soloRides.add(other);
      final key = await render(t);
      expect(find.text('Votre première balade'), findsOneWidget);
      expect(find.text(other.name), findsNothing);
      expect(other.reads, 0);
      await capture(t, key, 'mes-balades-vide');
      await t.tap(find.text('Nouvelle balade'));
      await t.pumpAndSettle();
      expect(find.text('Partir rouler'), findsOneWidget);
      expect(find.text('Rouler en mode Ride'), findsOneWidget);
      expect(find.text('Enregistrer uniquement'), findsOneWidget);
    },
  );

  for (final (label, width, scale) in [
    ('jour', 390.0, 1.0),
    ('nuit', 360.0, 1.0),
    ('compact', 320.0, 1.8),
  ]) {
    testWidgets('Private history · $label', (t) async {
      final other = _Ride(7, owner: 12);
      library.soloRides.addAll([_Ride(0), other, _Ride(1, missing: true)]);
      final key = await render(
        t,
        width: width,
        scale: scale,
        dark: label == 'nuit',
      );
      expect(find.text('2 balades'), findsOneWidget);
      expect(find.text('43,8 km'), findsOneWidget);
      expect(find.text('Décembre 2026'), findsOneWidget);
      expect(find.text('1 photo'), findsOneWidget);
      expect(find.text(other.name), findsNothing);
      expect(other.reads, 0);
      expect(find.byType(RoutePreview), findsOneWidget);
      expect(find.text('Nouvelle balade').hitTestable(), findsOneWidget);
      await capture(t, key, 'mes-balades-$label');
      await t.scrollUntilVisible(find.text('85 m'), 160);
      await t.pumpAndSettle();
      expect(find.text('43 s'), findsOneWidget);
      // The whole card is actionable, so the icon label can be merged into
      // the ride's semantics by InkWell.
      expect(
        find.bySemanticsLabel(RegExp('Tracé indisponible')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('A stored private preview never opens the GPS journal', (
    t,
  ) async {
    final ride = _Ride(1);
    library.soloRides.add(ride);
    store.seed(PreviewCache.key(ride.previewIdentity, true));
    await render(t);
    expect(ride.reads, 0);
    expect(store.reads, hasLength(1));
    expect(
      find.descendant(
        of: find.byType(SavedPreview),
        matching: find.byType(RawImage),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'Do not open GPS journals during a drag or preload the entire list',
    (t) async {
      final rides = List.generate(120, (i) => _Ride(i));
      library.soloRides.addAll(rides);
      await render(t);
      final before = rides.where((r) => r.reads > 0).length;
      expect(before, inInclusiveRange(1, 10));
      final gesture = await t.startGesture(
        t.getCenter(find.byType(CustomScrollView)),
      );
      for (int i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -180));
        await t.pump(const Duration(milliseconds: 60));
      }
      expect(rides.where((r) => r.reads > 0), hasLength(before));
      await gesture.up();
      await t.pumpAndSettle();
      expect(rides.where((r) => r.reads > 0).length, greaterThan(before));
      expect(rides.last.reads, 0);
      expect(find.byType(RideHistoryTile).evaluate().length, lessThan(10));
      expect(find.text('Nouvelle balade').hitTestable(), findsOneWidget);
    },
  );

  testWidgets('Open the matching private ride and return to the same history', (
    t,
  ) async {
    final ride = await t.runAsync(() => _savedRide(root, 10));
    library.soloRides.add(ride!);
    final lines = await t.runAsync(ride.preview);
    await render(t);
    expect(
      t.widget<RoutePreview>(find.byType(RoutePreview)).lines,
      same(lines),
    );
    await t.tap(find.text(ride.name));
    await t.pumpAndSettle();
    expect(t.widget<SoloDetail>(find.byType(SoloDetail)).ride, same(ride));
    final trace = find.byType(SoloTrace);
    for (
      var i = 0;
      i < 120 && t.widget<SoloTrace>(trace).recorded.isEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump();
    }
    expect(t.widget<SoloTrace>(trace).recorded, hasLength(10));
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Mes balades'), findsOneWidget);
    expect(find.text(ride.name), findsOneWidget);
  });
}
