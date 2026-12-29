import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:hollybike/offline/journal_transfer.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/offline_page.dart';
import 'package:hollybike/offline/personal_sync.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/positions/background/recording_progress.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const start = 1737702000000;
List<int> point(int i) => [
  start + i * 2000 + (i >= 20000 ? 3600000 : 0),
  500000 + i + (i >= 20000 ? 12000 : 0),
  4500000 + (math.sin(i / 2800) * 4000 + math.sin(i / 840) * 1100).round(),
  3500,
  40,
  1200,
];

Position fix(int index) {
  final p = point(index);
  return Position(
    longitude: p[1] / 1e5,
    latitude: p[2] / 1e5,
    timestamp: DateTime.fromMillisecondsSinceEpoch(p[0]),
    accuracy: 4,
    altitude: 350,
    speed: 12,
    heading: 0,
    speedAccuracy: 1,
    altitudeAccuracy: 0,
    headingAccuracy: 0,
  );
}

// Generate the middle of each part in one write. Exercise real rotation,
// flushing, a torn last row, process restart, and sealing at the boundaries.
Future<Recording> longRide(Directory dir, {bool personal = false}) async {
  var log = personal
      ? await Recording.personal(dir, 'Les cols du Vercors')
      : await Recording.begin(dir, 2, 8, 41, 'Les cols du Vercors', route: 17);
  for (var start = 0; start < 40000; start += Recording.partPoints) {
    expect(await log.append(fix(start)), isTrue);
    final number = start ~/ Recording.partPoints;
    final file = number == 0
        ? log.file
        : File('${log.file.path.replaceFirst(".open", "")}.part-$number');
    final text = StringBuffer();
    for (var i = start + 1; i < start + Recording.partPoints - 1; i++) {
      text.writeln(jsonEncode(point(i)));
    }
    text.write('[123,');
    await file.writeAsString(
      text.toString(),
      mode: FileMode.append,
      flush: true,
    );
    log = await Recording.read(log.file);
    expect(await log.append(fix(start + Recording.partPoints - 1)), isTrue);
  }
  return Recording.read(log.file);
}

void main() {
  loadVisualFonts();
  test('40 000 points, un journal après arrêt, une coupure GPS, aucune jonction dans le GPX', () async {
    final dir = await Directory.systemTemp.createTemp('holly-journal-parts');
    addTearDown(() => dir.delete(recursive: true));
    final log = await longRide(dir);
    expect(log.fixes.length, 40000);
    expect(log.gaps, [20000]);
    expect(log.full, isFalse);
    expect(log.gpx.split('<trkseg>').length, 3);
    final summary = RecordingProgress().take(
      log.fixes,
      breaks: log.gaps.toSet(),
    )!;
    expect(summary['durationMs'], 79996000);
    final middle = File(log.file.path.replaceFirst('.open', '.part-2'));
    final held = await middle.rename('${middle.path}.held');
    await expectLater(Recording.read(log.file), throwsFormatException);
    await held.rename(middle.path);
    final saved = await log.finish();
    final pending = await Recording.read(saved.file);
    expect(pending.gaps, [20000]);
    final parts = <int, List<int>>{};
    final accepted = <int>[];
    bool complete = false, offline = true;
    Future<Map<String, dynamic>> api(String path, [Object? value]) async {
      final req = value as Map;
      expect(path, JournalTransfer.endpoint);
      expect(req['owner'], 2);
      if (req['action'] == 'part') {
        final index = req['index'] as int;
        if (offline && index == 2) {
          throw const SocketException('Perte du réseau');
        }
        parts[index] = base64Decode(req['payload']);
        accepted.add(index);
      }
      if (req['action'] == 'finish') {
        final all = parts.values.expand((p) => p).toList();
        expect(req['digest'], sha256.convert(all).toString());
        final ride = jsonDecode(utf8.decode(all));
        expect(ride['points'], log.fixes);
        expect(ride['route'], 17);
        complete = true;
        throw const SocketException('Accusé perdu');
      }
      return {
        'owner': 2,
        'digest': req['digest'],
        'received': parts.keys.toList(),
        if (complete) 'journey': 51,
      };
    }

    await expectLater(
      pending.sync(api, () => true, () {}),
      throwsA(isA<SocketException>()),
    );
    final retry = await Recording.read(saved.file);
    expect(retry.progress!.received, 2);
    offline = false;
    await expectLater(
      retry.sync(api, () => true, () {}),
      throwsA(isA<SocketException>()),
    );
    await retry.sync(api, () => true, () {});
    expect(accepted, List.generate(parts.length, (i) => i));
    expect(complete, isTrue);
    await retry.erase();
    expect(await dir.list().toList(), isEmpty);
  });

  test(
    'Pause courte explicite, points et discontinuité survivent à la reprise',
    () async {
      final dir = await Directory.systemTemp.createTemp('holly-journal-pause');
      addTearDown(() => dir.delete(recursive: true));
      final log = await Recording.begin(dir, 2, 8, 41, 'Traversée');
      for (final i in [0, 1]) {
        await log.append(fix(i));
      }
      await log.startSection();
      await log.append(fix(2));
      await log.append(fix(3));
      final resumed = await Recording.read(log.file);
      expect(resumed.gaps, [2]);
      expect(jsonDecode(resumed.body)['breaks'], [2]);
      expect(resumed.gpx.split('<trkseg>').length, 3);
    },
  );

  test('40 000 points privés, reprise des parties sur le bon compte après redémarrage', () async {
    final dir = await Directory.systemTemp.createTemp('holly-journal-private');
    addTearDown(() => dir.delete(recursive: true));
    final folder = (await SoloRide.begin(
      dir,
      2,
      null,
      const SoloPlan.free(),
      'Vercors',
    )).dir;
    await longRide(folder, personal: true);
    final ride = await SoloRide.read(folder);
    await ride.complete();
    expect(ride.breaks, [20000]);
    expect(ride.seconds, 79996);
    final parts = <int, List<int>>{};
    bool paused = true;
    Future<Map<String, dynamic>> api(String path, [Object? value]) async {
      if (path == '/rider/personal?after=0') {
        return {'owner': 2, 'rides': [], 'more': false};
      }
      expect(path, JournalTransfer.endpoint);
      final req = value as Map;
      expect(req['owner'], 2);
      expect(req['personal'], ride.id);
      if (req['action'] == 'part') {
        final index = req['index'] as int;
        if (paused && index == 1) throw const SocketException('Coupure');
        expect(parts.containsKey(index), isFalse);
        parts[index] = base64Decode(req['payload']);
      }
      final done = req['action'] == 'finish';
      if (done) {
        final body = jsonDecode(
          utf8.decode(parts.values.expand((p) => p).toList()),
        );
        expect(body['ride']['fixes'], hasLength(40000));
        expect(body['ride']['breaks'], [20000]);
      }
      return {
        'owner': 2,
        'digest': req['digest'],
        'received': parts.keys.toList(),
        if (done) ...{'id': ride.id, 'revision': 1, 'deleted': false},
      };
    }

    final sync = PersonalSync(dir, 2, [ride], api, () {});
    await sync.refresh();
    expect(sync.progressFor(ride)?.received, 1);
    expect(ride.synced, isFalse);
    sync.close();
    final restored = await SoloRide.read(folder);
    final resumed = PersonalSync(dir, 2, [restored], api, () {});
    addTearDown(resumed.close);
    await resumed.readProgress();
    expect(resumed.progressFor(restored)?.received, 1);
    paused = false;
    await resumed.refresh();
    expect(restored.synced, isTrue);
    expect(resumed.progressFor(restored), isNull);
  });

  for (final (width, pending) in [
    (390.0, true),
    (320.0, true),
    (390.0, false),
  ]) {
    testWidgets(
      'Un seul journal avec chronologie à $width, en attente $pending',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final shelf = OfflineLibrary(
          directory: () async => throw UnsupportedError('stockage'),
          live: () async => false,
          api: (path, [body]) async => {},
        );
        addTearDown(shelf.dispose);
        shelf.recordings.add(
          Recording(
            File(pending ? 'gps-1.ready' : 'gps-1.open'),
            {'name': 'Les cols du Vercors', 'event': 8, 'owner': 2, 'step': 41},
            List.generate(40000, point),
          )..progress = pending ? (received: 2, total: 5) : null,
        );
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: width == 390 ? HollyTheme.dark : HollyTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(width == 390 ? 1 : 1.6),
                ),
                child: child!,
              ),
              home: OfflinePage(library: shelf, event: 8),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 interruption GPS'), findsOneWidget);
        if (pending) {
          expect(find.text('2 parties sur 5 reçues'), findsOneWidget);
          expect(find.text('Reprendre l’envoi'), findsOneWidget);
        } else {
          expect(find.text('Reprendre le GPS sans partage'), findsOneWidget);
          expect(find.text('Terminer le trajet'), findsOneWidget);
        }
        if (width == 390) {
          await capture(
            tester,
            key,
            pending ? 'journal-reprise' : 'journal-gps',
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
