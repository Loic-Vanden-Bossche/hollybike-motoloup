import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/offline/tiles.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/solo/solo_report.dart';
import 'package:hollybike/solo/personal_sync_status.dart';
import 'package:material_ui/material_ui.dart';

class _Account {
  final entries = <int, Json>{};
  final calls = <String>[];
  int uploads = 0, downloads = 0;
  bool offline = false, loseReceipt = false;
  int owner = 7;
  Completer<void>? wait;

  Future<Json> send(String path, [Object? raw]) async {
    calls.add(path);
    if (offline) throw DioException(requestOptions: RequestOptions(path: path));
    final uri = Uri.parse(path);
    expect(uri.pathSegments.take(2), ['rider', 'personal']);
    if (uri.pathSegments.length == 2) {
      await wait?.future;
      final after = int.parse(uri.queryParameters['after']!);
      final ids = entries.keys.where((id) => id > after).toList()..sort();
      return {
        'owner': owner,
        'rides': [
          for (final id in ids.take(1))
            <String, dynamic>{...entries[id]!}..remove('ride'),
        ],
        'more': ids.length > 1,
      };
    }
    final id = int.parse(uri.pathSegments[2]);
    final previous = entries[id];
    if (raw == null) {
      downloads++;
      return previous!;
    }
    final body = raw is String ? jsonDecode(raw) as Json : raw as Json;
    expect(body['owner'], owner);
    final remove = uri.path.endsWith('/delete');
    if (!remove) {
      uploads++;
      expect(body.keys, unorderedEquals(['owner', 'revision', 'ride']));
      expect(
        (body['ride'] as Map).keys,
        unorderedEquals([
          'name',
          'mode',
          'bike',
          'destination',
          'meters',
          'seconds',
          'ascent',
          'breaks',
          'fixes',
        ]),
      );
      if (previous != null &&
          jsonEncode(previous['ride']) == jsonEncode(body['ride'])) {
        return previous;
      }
      expect(body['revision'], previous?['revision'] ?? 0);
      expect(previous?['deleted'], isNot(true));
    }
    final row = entries[id] = {
      'id': id,
      'owner': owner,
      'deleted': remove,
      'revision': (previous?['revision'] ?? 0) + 1,
      'ride': body['ride'],
    };
    if (loseReceipt) {
      loseReceipt = false;
      throw DioException(requestOptions: RequestOptions(path: path));
    }
    return row;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late _Account api;
  final libraries = <OfflineLibrary>[];
  setUp(() async {
    root = await Directory.systemTemp.createTemp('hollybike-private-');
    api = _Account();
  });
  tearDown(() async {
    for (final lib in libraries) {
      if (!lib.closed) lib.dispose();
    }
    libraries.clear();
    await root.delete(recursive: true);
  });

  Future<OfflineLibrary> phone(String device) async {
    final lib = OfflineLibrary(
      directory: () async => Directory('${root.path}/$device/login'),
      session: (
        host: 'https://club.invalid',
        deviceId: device,
        email: 'user@example.invalid',
      ),
      api: api.send,
      live: () async => false,
    );
    libraries.add(lib);
    await lib.restore();
    expect(await lib.bindProfile(7), isTrue);
    await lib.privateSync!.refresh();
    return lib;
  }

  Future<SoloRide> create(OfflineLibrary lib, {bool legacy = false}) async {
    final ride = await SoloRide.begin(
      personalRoot(lib.root, lib.session!, 7),
      7,
      15,
      const SoloPlan.free(),
      'Vercors',
    );
    final journal = ride.journal!;
    for (final i in [0, 1, 2]) {
      final p = [
        1700000000000 + i * 5000,
        500000 + i * 60,
        4500000,
        4560 + i * 50,
        30,
        i > 0 ? 1500 : -1,
      ];
      journal.fixes.add(p);
      await journal.file.writeAsString(
        '${jsonEncode(p)}\n',
        mode: FileMode.append,
        flush: true,
      );
    }
    await ride.photo([1, 2, 3]);
    if (legacy) {
      await ride.complete();
      final file = File('${ride.dir.path}/ride.json');
      final old = (jsonDecode(await file.readAsString()) as Map)
        ..remove('privateRevision')
        ..remove('syncedBike');
      await file.writeAsString(jsonEncode(old));
      final local = await SoloRide.read(ride.dir);
      lib.soloRides.add(local);
      return local;
    }
    lib.soloRides.add(ride);
    return ride;
  }

  test('Only finished rides sync. Reinstallation restores the report, never a duplicate or photo', () async {
    final a = await phone('A');
    final ride = await create(a);
    await a.sync();
    expect(api.uploads, 0);
    await a.savePersonal(ride);
    await a.sync();
    expect(ride.synced, isTrue);
    expect(api.uploads, 1);
    expect(a.recordings, isEmpty);
    final b = await phone('B');
    final copy = b.soloRides.single;
    expect(copy.synced, isTrue);
    expect(copy.photos, isEmpty);
    expect(copy.record, ride.record);
    expect(
      (await SoloReport.load(copy)).journey,
      (await SoloReport.load(ride)).journey,
    );
    await b.sync();
    expect(api.downloads, 1);
    await copy.assign(27);
    await b.sync();
    await a.sync();
    expect(ride.bike, 27);
    expect(ride.photos, hasLength(1));
    expect((await SoloRide.read(ride.dir)).synced, isTrue);
    expect(api.uploads, 2);
    expect(api.entries, hasLength(1));
  });

  test('Historical import persists across a lost response and paginates without uploading drafts', () async {
    final a = await phone('A');
    final first = await create(a, legacy: true);
    final second = await create(a, legacy: true);
    await create(a);
    await a.sync();
    expect(api.entries, isEmpty);
    expect(a.privateSync!.legacy, hasLength(2));
    api.loseReceipt = true;
    await a.privateSync!.importLegacy([first, second]);
    expect(a.privateSync!.pending, 2);
    // The first upload reached the server but the first phone never got a
    // receipt. An offline motorcycle edit must not cause a permanent 409.
    await first.assign(24);
    a.dispose();
    final restarted = await phone('A');
    expect(restarted.privateSync!.pending, 0);
    expect(restarted.personal, isNotNull);
    expect(api.entries, hasLength(2));
    expect(api.uploads, 3);
    expect(api.entries[first.id]!['ride']['bike'], 24);
    final b = await phone('B');
    expect(b.soloRides.map((r) => r.id), [second.id, first.id]);
    expect(api.downloads, 3);
    expect(api.calls, contains('/rider/personal?after=${first.id}'));
  });

  test(
    'Remote deletion keeps local-only photos after restart, without the route',
    () async {
      final a = await phone('A');
      final ride = await create(a);
      await a.savePersonal(ride);
      await a.sync();
      final b = await phone('B');
      expect(b.soloRides.single.photos, isEmpty);
      await b.removePersonal(b.soloRides.single);
      await b.sync();
      await a.sync();
      expect(a.soloRides, isEmpty);
      expect(a.hasPersonalHistory, isTrue);
      expect(await ride.dir.exists(), isFalse);
      final file = a.privateSync!.retainedPhotos.single;
      expect(await file.readAsBytes(), [1, 2, 3]);
      expect(await file.parent.list().length, 1);
      a.dispose();
      expect(a.hasPersonalHistory, isFalse);
      final reopened = await phone('A');
      expect(reopened.hasPersonalHistory, isTrue);
      final recovered = reopened.privateSync!.retainedPhotos.single;
      expect(await recovered.readAsBytes(), [1, 2, 3]);
      await reopened.privateSync!.deleteRetained(recovered);
      expect(await recovered.exists(), isFalse);
      expect(reopened.privateSync!.retainedPhotos, isEmpty);
      expect(reopened.hasPersonalHistory, isFalse);
    },
  );

  test(
    'Private GPX keeps segments without dates or personal metadata by default',
    () async {
      final a = await phone('A');
      final ride = await create(a);
      ride.breaks.add(2);
      await a.savePersonal(ride);
      await a.sync();
      final xml = utf8.decode(await ride.gpxBytes());
      expect(xml, contains('<trkpt lat="45.0" lon="5.0">'));
      expect(xml, contains('</trkseg><trkseg>'));
      for (final value in ['<time>', 'Vercors', 'photo', 'bike=']) {
        expect(xml, isNot(contains(value)));
      }
      expect(
        utf8.decode(await ride.gpxBytes(includeTime: true)),
        contains('<time>2023-'),
      );
      expect(api.uploads, 1);
    },
  );

  test('Offline deletion survives restart, propagates, and beats stale bike changes', () async {
    final a = await phone('A');
    final ride = await create(a);
    await a.savePersonal(ride);
    await a.sync();
    final b = await phone('B');
    await b.soloRides.single.assign(29);
    api.offline = true;
    await a.removePersonal(ride);
    await a.sync();
    expect(a.privateSync!.pending, 1);
    a.dispose();
    api.offline = false;
    final next = await phone('A');
    expect(next.soloRides, isEmpty);
    expect(next.privateSync!.pending, 0);
    expect(api.entries[ride.id]!['ride'], isNull);
    await b.sync();
    expect(b.soloRides, isEmpty);
    expect(api.uploads, 1);
  });

  test(
    'A different owner or a closed session cannot import or send a journal',
    () async {
      final a = await phone('A');
      final ride = await create(a);
      api.owner = 9;
      await a.savePersonal(ride);
      await a.sync();
      expect(a.privateSync!.error, isNotNull);
      expect(api.uploads, 0);
      api.owner = 7;
      api.wait = Completer<void>();
      final running = a.sync();
      a.dispose();
      api.wait!.complete();
      await running;
      expect(api.uploads, 0);
      expect(ride.synced, isFalse);
    },
  );

  test(
    'A missing local GPS file is restored without replacing private photos',
    () async {
      final lib = await phone('A');
      final ride = await create(lib);
      await lib.savePersonal(ride);
      await lib.sync();
      final trace = await ride.trace();
      lib.dispose();
      await File('${ride.dir.path}/track.open').delete();
      final restarted = await phone('A');
      final restored = restarted.soloRides.single;
      expect(await restored.trace(), trace);
      expect(await restored.photos.single.readAsBytes(), [1, 2, 3]);
      expect(restored.missingTrack, isFalse);
      expect(api.downloads, 1);
      expect(api.uploads, 1);
    },
  );

  test('An unrelated remote ID or deletion cannot overwrite an unacknowledged journal', () async {
    final lib = await phone('A');
    final ride = await create(lib);
    await ride.complete();
    final trace = await ride.trace();
    final body = jsonDecode(await ride.privatePayload())['ride']
      ..['name'] = 'Autre balade';
    api.entries[ride.id] = {
      'owner': 7,
      'id': ride.id,
      'revision': 1,
      'deleted': false,
      'ride': body,
    };
    await lib.sync();
    expect(lib.privateSync!.error, isNotNull);
    expect(ride.synced, isFalse);
    api.entries[ride.id]!.addAll({'deleted': true, 'ride': null});
    await lib.sync();
    expect(lib.privateSync!.pending, 1);
    expect(lib.soloRides.single, same(ride));
    expect(await ride.trace(), trace);
    expect(api.uploads, 0);
  });

  test('A corrupted journal is preserved and does not block the rest of the import', () async {
    final a = await phone('A');
    final old = await create(a, legacy: true);
    final good = await create(a, legacy: true);
    final file = File('${old.dir.path}/track.open');
    final original = await file.readAsString();
    await file.writeAsString('invalid\n');
    await a.privateSync!.importLegacy([old, good]);
    expect(await file.readAsString(), 'invalid\n');
    expect(a.privateSync!.pending, 1);
    expect(a.privateSync!.error, isNotNull);
    expect(api.entries.keys, [good.id]);
    expect(good.synced, isTrue);
    final sync = a.privateSync!;
    expect(sync.errorFor(good), isNull);
    expect(sync.failed, [old]);
    await file.writeAsString(original);
    await good.assign(52);
    await sync.retry(old);
    expect(sync.failed, isEmpty);
    expect(old.synced, isTrue);
    expect(
      good.synced,
      isFalse,
      reason: 'Targeted retry ignores other unsent edits',
    );
  });

  testWidgets('Migration of past private GPS traces requires confirmation', (
    tester,
  ) async {
    final lib = (await tester.runAsync(() async {
      final a = await phone('A');
      await create(a, legacy: true);
      return a;
    }))!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PersonalSyncStatus(library: lib)),
      ),
    );
    await tester.tap(find.text('Sauvegarder sur mon compte'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Les photos resteront sur ce téléphone'),
      findsOneWidget,
    );
    await tester.tap(find.text('Garder en local'));
    await tester.pumpAndSettle();
    expect(lib.privateSync!.legacy, hasLength(1));
    expect(api.uploads, 0);
  });
}
