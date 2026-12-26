import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/navigation/guide_details.dart';
import 'package:hollybike/journey/navigation/guide_exit.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart'
    show ListenableProvider, MultiProvider, Provider;

import 'event/visual_helpers.dart';
import 'navigation_test.dart' show journey, p;

Recording _log({bool solo = false, bool shared = false}) => Recording(
  File('guide-test.open'),
  {'personal': solo, 'event': 8, 'step': 42, 'shared': shared},
  [
    [1000, 0, 0, 0, 10, 0],
    [2000, 10, 0, 0, 10, 0],
  ],
);

class _Ride extends Fake implements SoloRide {
  @override
  Recording? journal = _log(solo: true);
  @override
  bool get saved => journal == null;
  @override
  int meters = 10;
}

class _Sharing extends Fake implements MyPositionBloc {
  @override
  MyPositionState state = const MyPositionState(isRunning: true, eventId: 8);
  bool stopped = false;
  final requests = <int>[];
  @override
  Future<bool> stopSharing(int eventId) async {
    requests.add(eventId);
    if (stopped) state = const MyPositionState();
    return stopped;
  }
}

class _Library extends OfflineLibrary {
  _Library()
    : super(
        directory: () async => throw UnimplementedError(),
        api: (_, [payload]) async => throw UnimplementedError(),
        live: () async => false,
      );
  int attempts = 0;
  Completer<bool>? result;
  @override
  Future<void> finish(Recording log) async {
    attempts++;
    if (result != null && !await result!.future) return;
    active = null;
    completed.add((log.event, log.step));
    recordings.remove(log);
  }

  @override
  Future<void> savePersonal(SoloRide ride, {String? title}) async {
    attempts++;
    active = null;
    (ride as _Ride).journal = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  late StreamController<Position> input;
  late _Library library;
  late DateTime now;
  setUp(() {
    input = StreamController<Position>.broadcast(sync: true);
    library = _Library();
    now = DateTime.now();
  });
  tearDown(() async {
    library.active = null;
    library.dispose();
    await input.close();
  });

  void fix(double speed) {
    final point = p(0, 50);
    now = now.add(const Duration(seconds: 1));
    input.add(
      Position(
        latitude: point.y,
        longitude: point.x,
        timestamp: now,
        accuracy: 3,
        altitude: 0,
        altitudeAccuracy: 1,
        heading: 0,
        headingAccuracy: 1,
        speed: speed,
        speedAccuracy: .2,
      ),
    );
  }

  Future<void> open(WidgetTester t, [GuideRecording? recording]) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final key = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ListenableProvider<OfflineLibrary?>.value(value: library),
          if (recording?.gps case final gps?)
            Provider<MyPositionBloc>.value(value: gps),
        ],
        child: MaterialApp(
          theme: HollyTheme.dark,
          navigatorKey: key,
          home: const Scaffold(body: Text('Balade')),
        ),
      ),
    );
    unawaited(
      key.currentState!.push<bool>(
        MaterialPageRoute(
          builder: (_) => GuidancePage(
            title: 'Les Bauges',
            route: journey().original,
            clock: () => now,
            positions: input.stream,
            recording: recording,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(input.hasListener, isTrue);
    fix(0);
    await t.pump();
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pump();
  }

  final cross = find.byTooltip('Quitter le guidage');
  final stop = find.text('Arrêter le guidage');
  final finish = find.text('Terminer la balade');

  testWidgets('back and close ask the same question without suspending GPS', (
    t,
  ) async {
    await open(t);
    await t.tap(find.text('Trajet'));
    await t.pump();
    expect(find.byType(GuideDetails), findsOneWidget);
    await back(t);
    expect(find.byType(GuideDetails), findsNothing);
    expect(stop, findsNothing);

    await t.tap(cross);
    await t.pump();
    expect(stop, findsOneWidget);
    expect(finish, findsNothing);
    expect(input.hasListener, isTrue);
    await back(t);
    expect(stop, findsNothing);
    await back(t);
    expect(stop, findsOneWidget);
    await t.tap(stop);
    await t.pumpAndSettle();
    expect(find.text('Balade'), findsOneWidget);
    expect(input.hasListener, isFalse);
  });

  testWidgets('movement cancels a pending exit and blocks both exit controls', (
    t,
  ) async {
    await open(t);
    await back(t);
    expect(stop, findsOneWidget);
    fix(12);
    await t.pump();
    expect(stop, findsNothing);
    await back(t);
    await t.tap(cross);
    await t.pump();
    expect(find.byType(GuidancePage), findsOneWidget);
    expect(stop, findsNothing);
    expect(input.hasListener, isTrue);
    fix(0);
    await t.pump();
    await back(t);
    expect(stop, findsOneWidget);
    await t.tap(find.text('Continuer le guidage'));
    await t.pump();
    expect(stop, findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('stopping guidance alone keeps the recording alive', (t) async {
    final log = _log();
    library.recordings.add(log);
    library.active = log;
    await open(t, GuideRecording(library, eventId: 8, stepId: 42));
    await back(t);
    expect(finish, findsOneWidget);
    await t.tap(stop);
    await t.pumpAndSettle();
    expect(library.active, same(log));
    expect(library.attempts, 0);
    expect(find.byType(GuidancePage), findsNothing);
  });

  testWidgets('a private ride must reach 10 m before it can be saved', (
    t,
  ) async {
    final ride = _Ride()..meters = 9;
    library.soloRides.add(ride);
    library.active = ride.journal;
    await open(t, GuideRecording(library, ride: ride));
    await back(t);
    expect(find.text('Disponible dès 10 m enregistrés.'), findsOneWidget);
    await t.tap(finish);
    await t.pump();
    expect(library.attempts, 0);
    ride.meters++;
    fix(0);
    await t.pump();
    await t.tap(finish);
    await t.pumpAndSettle();
    expect(library.attempts, 1);
    expect(ride.saved, isTrue);
    expect(find.byType(GuidancePage), findsNothing);
  });

  testWidgets('a failed save stays on the page and allows a retry', (t) async {
    final log = _log();
    library.recordings.add(log);
    library.active = log;
    library.result = Completer<bool>();
    await open(t, GuideRecording(library, eventId: 8, stepId: 42));
    await back(t);
    await t.tap(finish);
    await t.pump();
    await back(t);
    expect(library.attempts, 1);
    expect(find.byType(GuideExit), findsOneWidget);
    library.result!.complete(false);
    await t.pumpAndSettle();
    expect(find.textContaining('Sauvegarde non confirmée'), findsOneWidget);
    expect(input.hasListener, isTrue);
    library.result = null;
    await t.tap(finish);
    await t.pumpAndSettle();
    expect(library.attempts, 2);
    expect(find.byType(GuidancePage), findsNothing);
  });

  testWidgets('another ride, stage or replacement journal cannot be finished', (
    t,
  ) async {
    final log = _log();
    library.recordings.add(log);
    library.active = log;
    expect(GuideRecording(library).linked, isFalse);
    expect(GuideRecording(library, eventId: 9, stepId: 42).linked, isFalse);
    expect(GuideRecording(library, eventId: 8, stepId: 43).linked, isFalse);
    await open(t, GuideRecording(library, eventId: 8, stepId: 42));
    await back(t);
    expect(finish, findsOneWidget);
    final replacement = _log();
    library.recordings[0] = replacement;
    library.active = replacement;
    await t.tap(finish);
    await t.pumpAndSettle();
    expect(library.attempts, 0);
    expect(library.active, same(replacement));
    expect(finish, findsNothing);
    expect(stop, findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  test('a shared recording must still match the active GPS event', () {
    final gps = _Sharing();
    library.recordings.add(_log(shared: true));
    final bound = GuideRecording(library, gps: gps, eventId: 8, stepId: 42);
    expect(bound.linked, isTrue);
    expect(bound.continues, contains('partage'));
    gps.state = const MyPositionState(isRunning: true, eventId: 9);
    expect(bound.linked, isFalse);
    gps.state = const MyPositionState();
    expect(bound.linked, isFalse);
  });

  testWidgets(
    'a live draft resumed locally finishes without touching sharing',
    (t) async {
      final gps = _Sharing()..state = const MyPositionState();
      final log = _log(shared: true);
      library.recordings.add(log);
      library.active = log;
      await open(t, GuideRecording(library, gps: gps, eventId: 8, stepId: 42));
      await back(t);
      expect(finish, findsOneWidget);
      await t.tap(finish);
      await t.pumpAndSettle();
      expect(gps.requests, isEmpty);
      expect(library.attempts, 1);
      expect(find.byType(GuidancePage), findsNothing);
    },
  );

  testWidgets('a failed live stop never seals the journal or exits guidance', (
    t,
  ) async {
    final gps = _Sharing();
    library.recordings.add(_log(shared: true));
    await open(t, GuideRecording(library, gps: gps, eventId: 8, stepId: 42));
    await back(t);
    await t.tap(finish);
    await t.pumpAndSettle();
    expect(gps.requests, [8]);
    expect(library.attempts, 0);
    expect(find.textContaining('Sauvegarde non confirmée'), findsOneWidget);
    gps.stopped = true;
    await t.tap(finish);
    await t.pumpAndSettle();
    expect(gps.requests, [8, 8]);
    expect(library.attempts, 1);
    expect(find.byType(GuidancePage), findsNothing);
  });
}
