import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/event/group/ride_group_screen.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_state.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/group/group_board.dart';
import 'package:hollybike/event/group/group_sheets.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

RideGroup fixture({String phase = 'Now', int self = 1, bool longName = false}) {
  final now = DateTime(2026, 6, 6, 9, 15).millisecondsSinceEpoch;
  final live = phase == 'Now';
  Map<String, dynamic> rider(
    int id,
    String name, {
    String duty = 'rider',
    int? pilot,
    String attendance = 'here',
    String? signal,
    String pace = 'easy',
  }) => {
    'id': id,
    'name': name,
    'organizer': id == 1,
    'pace': pace,
    'duty': duty,
    'pilot': pilot,
    'attendance': phase == 'Pending' ? 'pending' : attendance,
    'arrival': attendance == 'late' ? now + 900000 : null,
    'signal': live ? signal : null,
    'reported': live && signal != null ? now - 24000 * id : null,
  };
  return RideGroup.fromJson({
    'self': self,
    'phase': phase,
    'start': now + (live ? -1800000 : 300000),
    'now': now,
    'members': [
      rider(1, 'Camille', duty: 'lead', signal: 'ok'),
      rider(
        2,
        longName ? 'Alexandre Dupré de la Roche-sur-Foron' : 'Alexis',
        signal: 'mechanical',
      ),
      rider(3, 'Léna', pilot: 2),
      rider(4, 'Marine', duty: 'sweep', signal: 'pause'),
      rider(5, 'Olivier', duty: 'lead', pace: 'steady'),
      rider(6, 'Jess', attendance: 'late', pace: 'steady', signal: 'meet'),
      rider(7, 'Nina', pace: 'steady', attendance: 'pending'),
      rider(8, 'Gaël', pace: 'steady', duty: 'sweep', signal: 'fuel'),
    ],
  });
}

Future<GlobalKey> display(
  WidgetTester tester,
  RideGroup g, {
  double width = 390,
  double scale = 1,
  ValueChanged<Map<String, dynamic>>? onChange,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: g.live ? HollyTheme.dark : HollyTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              Future<void> edit(Widget sheet) async {
                final change = await groupSheet(context, sheet);
                if (change != null) onChange?.call(change);
              }

              return GroupBoard(
                group: g,
                now: g.now,
                positions: {
                  1: g.now - 12000,
                  2: g.now - 200000,
                  4: g.now - 8000,
                },
                onRefresh: () async {},
                onAssign: (m) => edit(AssignmentSheet(group: g, member: m)),
                onAttendance: (m) => edit(AttendanceSheet(group: g, member: m)),
                onSignal: () => edit(
                  SignalChoices(
                    current: g.me.signal,
                    ready: true,
                    message: '',
                    onSelect: (value) => Navigator.pop(
                      context,
                      <String, dynamic>{'value': value},
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

class _People extends Cubit<UserPositionsState> {
  _People() : super(UserPositionsInitial());
}

class _Gps extends GeolocatorPlatform {
  final fixes = StreamController<Position>.broadcast();
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      fixes.stream;
  @override
  double distanceBetween(
    double startLatitude,
    double startLongitude,
    double endLatitude,
    double endLongitude,
  ) => 0;
  void sample(int age, double speed) {
    fixes.add(
      Position(
        latitude: 45,
        longitude: 6,
        timestamp: DateTime.now().subtract(Duration(seconds: age)),
        accuracy: 4,
        altitude: 300,
        altitudeAccuracy: 1,
        heading: 50,
        headingAccuracy: 1,
        speed: speed,
        speedAccuracy: .2,
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  testWidgets(
    'a live signal requires a stop, sends no coordinates and refreshes the group',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final old = GeolocatorPlatform.instance;
      final gps = _Gps();
      GeolocatorPlatform.instance = gps;
      addTearDown(() async {
        GeolocatorPlatform.instance = old;
        await gps.fixes.close();
      });
      final people = _People();
      addTearDown(people.close);
      final client = DioClient(host: 'http://127.0.0.1/api');
      addTearDown(client.dio.close);
      final requests = <RequestOptions>[];
      String? signal;
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            if (request.method == 'PATCH') signal = request.data['value'];
            final now = DateTime.now().millisecondsSinceEpoch;
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: <String, dynamic>{
                  'self': 1,
                  'phase': 'Now',
                  'start': now - 600000,
                  'now': now,
                  'members': [
                    <String, dynamic>{
                      'id': 1,
                      'name': 'Camille',
                      'organizer': false,
                      'pace': 'main',
                      'duty': 'rider',
                      'attendance': 'here',
                      'signal': signal,
                      'reported': signal == null ? null : now,
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      final api = RideGroupApi(client, 42);
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: RideGroupScreen(api: api, self: 1, people: people),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests.single.uri.path, '/api/events/42/group');
      await tester.tap(find.text('Envoyer un statut'));
      await tester.pumpAndSettle();
      expect(gps.fixes.hasListener, isTrue);
      gps.sample(5, 9);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Besoin d’essence'));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'PATCH'), isEmpty);
      gps.sample(4, 0);
      gps.sample(0, 0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Besoin d’essence'));
      await tester.pumpAndSettle();
      expect(requests.singleWhere((r) => r.method == 'PATCH').data, {
        'action': 'signal',
        'value': 'fuel',
      });
      expect(find.text('Modifier mon statut'), findsOneWidget);
      expect(gps.fixes.hasListener, isFalse);
      final before = requests.length;
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(requests.length, greaterThan(before));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'regrouping requires a local stop and explicit route request; no signal is sent',
    (tester) async {
      final old = GeolocatorPlatform.instance;
      final gps = _Gps();
      GeolocatorPlatform.instance = gps;
      addTearDown(() async {
        GeolocatorPlatform.instance = old;
        await gps.fixes.close();
      });
      Position? requested;
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  requested = await showGroupSheet<Position>(
                    context,
                    const SignalSheet.regroup(destination: 'Belvédère du lac'),
                  );
                },
                child: const Text('Rejoindre'),
              ),
            ),
          ),
        ),
      );
      expect(gps.fixes.hasListener, isFalse);
      await tester.tap(find.text('Rejoindre'));
      await tester.pumpAndSettle();
      expect(gps.fixes.hasListener, isTrue);
      expect(find.text('Tout va bien'), findsNothing);
      gps.sample(5, 12);
      await tester.pumpAndSettle();
      expect(find.textContaining('En mouvement'), findsOneWidget);
      final calculate = find.text('Calculer et guider');
      await tester.tap(calculate);
      await tester.pump();
      expect(requested, isNull);
      gps.sample(4, 0);
      gps.sample(0, 0);
      await tester.pumpAndSettle();
      expect(requested, isNull);
      await tester.tap(calculate);
      await tester.pumpAndSettle();
      expect(requested?.longitude, 6);
      expect(gps.fixes.hasListener, isFalse);
    },
  );

  test(
    'pilots are followed by their passenger, with lead first and sweep last',
    () {
      final g = fixture();
      expect(g.forPace('easy').map((m) => m.id), [1, 2, 3, 4]);
      expect(g.pilotsFor(4).map((m) => m.id), [1, 5, 6, 7, 8]);
      expect(g.pilotsFor(3).map((m) => m.id), contains(2));
      expect(g.holder('easy', 'rider'), isNull);
    },
  );

  test('stationary fixes expire and any motion, missing speed or poor accuracy locks again', () {
    final stop = StopCheck();
    void fix(
      int t, {
      double speed = 0,
      double accuracy = 10,
      double distance = 0,
      int? time,
    }) => stop.accept(
      now: t,
      time: time ?? t,
      speed: speed,
      accuracy: accuracy,
      distance: distance,
    );
    fix(10000);
    fix(12999);
    expect(stop.stopped(12999), isFalse);
    fix(13000);
    expect(stop.stopped(13000), isTrue);
    expect(stop.stopped(19001), isFalse);
    fix(20000);
    expect(stop.stopped(20000), isFalse);
    fix(23000, speed: 5);
    expect(stop.stopped(23000), isFalse);
    expect(stop.moving, isTrue);
    fix(24000);
    fix(27000, distance: 20);
    expect(stop.stopped(27000), isFalse);
    fix(28000);
    fix(31000, speed: -1);
    expect(stop.stopped(31000), isFalse);
    fix(32000);
    fix(35000, accuracy: 100);
    expect(stop.stopped(35000), isFalse);
    fix(36000);
    fix(39000);
    fix(45000, time: 37000);
    expect(stop.stopped(45000), isFalse);
    fix(46000);
    fix(49000);
    stop.reset();
    expect(stop.stopped(49000), isFalse);
  });

  testWidgets(
    'group overview distinguishes reported delay, missing check-in and old GPS',
    (tester) async {
      final key = await display(tester, fixture());
      await capture(tester, key, 'groupe-live');
      expect(find.text('GPS ancien · il y a 3 min'), findsOneWidget);
      expect(find.text('GPS il y a 12 s'), findsOneWidget);
      await tester.tap(find.text('À aider'));
      await tester.pumpAndSettle();
      expect(find.text('Alexis'), findsOneWidget);
      expect(find.text('Gaël'), findsOneWidget);
      expect(find.text('Marine'), findsNothing);
      await tester.tap(find.text('En retard'));
      await tester.pumpAndSettle();
      expect(find.text('Jess'), findsOneWidget);
      expect(find.text('Nina'), findsNothing);
      await tester.tap(find.text('À confirmer'));
      await tester.pumpAndSettle();
      expect(find.text('Jess'), findsNothing);
      expect(find.text('Nina'), findsOneWidget);
    },
  );

  testWidgets(
    'assignment identifies the previous lead and the target explicitly',
    (tester) async {
      Map<String, dynamic>? result;
      final key = await display(
        tester,
        fixture(phase: 'Scheduled'),
        onChange: (r) => result = r,
      );
      await capture(tester, key, 'groupe-preparation');
      await tester.tap(find.text('Marine'));
      await tester.pumpAndSettle();
      await capture(tester, key, 'groupe-repartition');
      expect(find.text('Rôle sur la route'), findsOneWidget);
      expect(find.textContaining('droits de gestion'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AssignmentSheet),
          matching: find.text('Ouvreur'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Remplacer Camille'));
      await tester.tap(find.text('Remplacer Camille'));
      await tester.pumpAndSettle();
      expect(result, {
        'action': 'assign',
        'target': 4,
        'pace': 'easy',
        'duty': 'lead',
        'replace': 1,
      });
    },
  );

  testWidgets(
    'a passenger follows the selected pilot; a draft has no check-in',
    (tester) async {
      Map<String, dynamic>? result;
      await display(
        tester,
        fixture(phase: 'Pending'),
        onChange: (r) => result = r,
      );
      expect(find.text('Signaler ma présence'), findsNothing);
      await tester.tap(find.text('Léna'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Olivier').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(result, {
        'action': 'assign',
        'target': 3,
        'pace': 'steady',
        'duty': 'rider',
        'pilot': 5,
      });
    },
  );

  testWidgets('personal ETA is relative to the scheduled departure', (
    tester,
  ) async {
    Map<String, dynamic>? result;
    final key = await display(
      tester,
      fixture(phase: 'Scheduled', self: 7),
      onChange: (r) => result = r,
    );
    await tester.tap(find.text('Signaler ma présence'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 min'));
    await tester.pumpAndSettle();
    await capture(tester, key, 'groupe-retard');
    await tester.tap(find.text('Annoncer mon arrivée à 09:35'));
    await tester.pumpAndSettle();
    expect(result, {
      'action': 'attendance',
      'target': 7,
      'value': 'late',
      'minutes': 15,
    });
  });

  testWidgets('five live options including clearing an existing status', (
    tester,
  ) async {
    Map<String, dynamic>? result;
    final key = await display(tester, fixture(), onChange: (r) => result = r);
    await tester.tap(find.text('Modifier mon statut'));
    await tester.pumpAndSettle();
    await capture(tester, key, 'groupe-statuts');
    for (final label in rideSignals.values) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Effacer mon statut'));
    await tester.pumpAndSettle();
    expect(result, {'value': 'clear'});
  });

  testWidgets('when moving, even clearing a status is locked', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SignalChoices(
              current: 'fuel',
              ready: false,
              message: 'En mouvement',
              onSelect: (_) => fail('Unlocked'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Tout va bien'));
    await tester.tap(find.text('Effacer mon statut'));
    await tester.pumpAndSettle();
  });

  testWidgets('small screens and large type keep controls accessible', (
    tester,
  ) async {
    await display(tester, fixture(longName: true), width: 320, scale: 1.75);
    await tester.ensureVisible(find.textContaining('Alexandre').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Alexandre').first);
    await tester.pumpAndSettle();
    expect(find.text('Enregistrer'), findsOneWidget);
    expect(find.text('Passager'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
