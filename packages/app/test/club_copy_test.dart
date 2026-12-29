import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show FormData;
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/solo/club_copy.dart';
import 'package:hollybike/solo/club_copy_screen.dart';
import 'package:hollybike/solo/solo_club.dart';
import 'package:hollybike/solo/field_note.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

List<Point> _track(List<int> x) => [
  for (final n in x) [n / 1000, 0.0],
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  test(
    'each radius cuts independently without bridging pauses or changing GPS',
    () {
      final path = _track([0, 1, 2, 3, 10, 11, 12, 13]);
      final before = jsonEncode(path);
      final copy = ClubCopy(path, [4], startRadius: 100, endRadius: 0);
      expect(copy.lines, [path.sublist(1, 4), path.sublist(4)]);
      expect(copy.meters, closeTo(556, 1));
      expect(copy.reentered, isFalse);
      final reverse = ClubCopy(path, [4], startRadius: 0, endRadius: 250);
      expect(reverse.lines, [path.sublist(0, 4)]);
      expect(reverse.reentered, isFalse);
      expect(jsonEncode(path), before);
      expect(() => copy.lines.first.first[0] = 0, throwsUnsupportedError);
    },
  );

  test(
    'a sparse crossing splits the trace even when both fixes are outside',
    () {
      final path = _track([0, 2, 3, -3, -4]);
      final copy = ClubCopy(path, [], startRadius: 100, endRadius: 0);
      expect(copy.lines, [path.sublist(1, 3), path.sublist(3)]);
      expect(copy.reentered, isTrue);
      expect(copy.meters, closeTo(222, 1));
    },
  );

  test('round trip, repeated visits, overlapping masks and short tracks', () {
    final path = _track([0, 1, 2, 3, 0, 1, 2, 0]);
    for (final (start, end) in [(0, 100), (100, 0), (100, 100)]) {
      final copy = ClubCopy(path, [], startRadius: start, endRadius: end);
      expect(copy.lines, [path.sublist(1, 4), path.sublist(5, 7)]);
      expect(copy.reentered, isTrue);
    }
    final hidden = ClubCopy(path, [], startRadius: 500, endRadius: 500);
    expect(hidden.lines, isEmpty);
    expect(hidden.meters, 0);
    final brief = ClubCopy(
      _track([0, 2, 0, 2, 3]),
      [],
      startRadius: 100,
      endRadius: 0,
    );
    expect(brief.reentered, isTrue);
    expect(brief.lines.single, _track([2, 3]));
  });

  test(
    'resume restores the exact reviewed geometry or refuses the transfer',
    () {
      final path = _track([0, 2, 3, 4, 5]);
      final copy = ClubCopy(path, [], startRadius: 100, endRadius: 100);
      final restored = ClubCopy.restore(path, [], copy.protection);
      expect(restored.lines, copy.lines);
      expect(() => ClubCopy.restore(path, [], null), throwsFormatException);
      expect(
        () => ClubCopy.restore(path, [], {...copy.protection, 'start': 0}),
        throwsFormatException,
      );
      path[2][1] = 0.001;
      expect(
        () => ClubCopy.restore(path, [], copy.protection),
        throwsFormatException,
      );
    },
  );

  test('a failed second stage cannot resume with an unmasked route', () async {
    final root = await Directory.systemTemp.createTemp('hollybike-copy-');
    addTearDown(() => root.delete(recursive: true));
    final ride = await SoloRide.begin(
      root,
      7,
      42,
      const SoloPlan.free(),
      'Privée',
    );
    final log = ride.journal!;
    final path = _track([0, 2, 3, 4, -3, -4, -5, -6]);
    for (var i = 0; i < path.length; i++) {
      log.fixes.add([10000 * i, (path[i][0] * 1e5).round(), 0, 3100, 20, 600]);
    }
    await log.file.writeAsString(
      log.fixes.map((f) => '${jsonEncode(f)}\n').join(),
      mode: FileMode.append,
    );
    await ride.complete();
    final hidden = await FieldNote.add(ride.dir, 'other', 'Privé', path.first);
    final checked = await FieldNote.add(
      ride.dir,
      'mud',
      'Près du pont',
      path[1],
    );
    await FieldNote.add(ride.dir, 'water', 'Non coché', path[2]);
    final notes = <Map>[];
    final selected = ClubCopy(
      path,
      ride.breaks,
      startRadius: 100,
      endRadius: 100,
    ).withNotes([checked.id]);
    final uploaded = <Object>[], calls = <String>[], linked = <int>[];
    var next = 10, fail = true;
    Future<Map<String, dynamic>> send(String url, [Object? payload]) async {
      calls.add(url);
      switch (url) {
        case '/events':
          return {'id': 5};
        case '/events/5':
          return {'status': 'Pending'};
        case '/journeys':
          return {'id': next++};
        case '/journeys/10/file':
        case '/journeys/11/file':
          if (fail && url.contains('11')) {
            throw const SocketException('Interrupted');
          }
          final file = (payload as FormData).files.single.value;
          uploaded.add(jsonDecode(await utf8.decodeStream(file.finalize())));
          return {'file': 'trace'};
        case '/events/5/workshop':
          notes.add(payload as Map);
          if (notes.length == 1) throw const SocketException('Ack lost');
          return {};
        case '/events/5/journey-steps':
          if (payload == null) return {'journey_steps': []};
          linked.add((payload as Map)['journey_id']);
          return {};
      }
      throw StateError(url);
    }

    final draft = SoloClub(ride, send);
    final form = EventFormData(
      name: 'Les lacs',
      description: null,
      startDate: DateTime(2027, 5, 1),
      endDate: null,
    );
    await expectLater(draft.create(form), throwsStateError);
    await expectLater(
      draft.create(
        form,
        copy: ClubCopy(path, [], startRadius: 2000, endRadius: 2000),
      ),
      throwsFormatException,
    );
    await expectLater(
      draft.create(form, copy: selected.withNotes([hidden.id])),
      throwsFormatException,
    );
    expect(calls, isEmpty);
    await expectLater(
      draft.create(form, copy: selected),
      throwsA(isA<SocketException>()),
    );
    expect(linked, [10]);
    fail = false;
    final reloaded = await SoloRide.read(ride.dir);
    final resume = SoloClub(reloaded, send);
    final beforeRetry = calls.length;
    final fresh = await reloaded.trace();
    final full = ClubCopy(fresh, reloaded.breaks, startRadius: 0, endRadius: 0);
    await expectLater(resume.create(null, copy: full), throwsFormatException);
    expect(calls, hasLength(beforeRetry));
    final preview = resume.pendingCopy(fresh, await resume.read())!;
    expect(preview.lines, selected.lines);
    expect(preview.noteIds, [checked.id]);
    await expectLater(
      resume.create(null, copy: preview.withNotes([])),
      throwsFormatException,
    );
    await expectLater(
      resume.create(null, copy: preview),
      throwsA(isA<SocketException>()),
    );
    expect(await resume.create(null, copy: preview), 5);
    expect(linked, [10, 11]);
    expect(notes.map((n) => n['clientId']), [checked.id, checked.id]);
    expect(notes.map((n) => n['text']), everyElement('Près du pont'));
    expect(notes.last.containsKey('payload'), isFalse);
    expect(uploaded, [
      for (final line in selected.lines) jsonDecode(geometry(line)),
    ]);
    expect(await reloaded.trace(), path);
    expect(calls.where((s) => s == '/events'), hasLength(1));
  });

  testWidgets(
    'review uses cached tiles only and returns exactly the visible lines',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final old = PreviewTiles.shared;
      addTearDown(() => PreviewTiles.shared = old);
      var requests = 0;
      PreviewTiles.shared = PreviewTiles(
        fetch: (_, _) async {
          requests++;
          throw StateError('Unexpected tile download');
        },
      );
      final path = _track([0, 1, 3, 4, 5, 7, 8, 9]);
      final key = GlobalKey();
      ClubCopy? chosen;
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          builder: (_, child) => RepaintBoundary(key: key, child: child),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                chosen = await Navigator.of(context).push<ClubCopy>(
                  MaterialPageRoute(
                    builder: (_) =>
                        ClubCopyScreen(trace: path, breaks: const []),
                  ),
                );
              },
              child: const Text('Aperçu'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Aperçu'));
      await tester.pumpAndSettle();
      await capture(tester, key, 'club-copy-night');
      RoutePreview visible() =>
          tester.widget<RoutePreview>(find.byType(RoutePreview));
      expect(visible().lines, [path.sublist(2, 5)]);
      await tester.tap(find.byTooltip('Agrandir le tracé partagé'));
      await tester.pumpAndSettle();
      expect(visible().lines, [path.sublist(2, 5)]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      tester.widget<Slider>(find.byType(Slider).first).onChanged!(0);
      await tester.pumpAndSettle();
      final shown = visible().lines;
      expect(shown, [path.sublist(0, 5)]);
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(chosen!.lines, same(shown));
      expect(requests, 0);
    },
  );

  testWidgets('resume shows the removed crossings and locks the radii', (
    tester,
  ) async {
    final path = _track([0, 2, 3, -3, -4]);
    final copy = ClubCopy(path, [], startRadius: 100, endRadius: 0);
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: ClubCopyScreen(trace: path, breaks: const [], pending: copy),
      ),
    );
    expect(
      find.textContaining('repasse dans une zone masquée'),
      findsOneWidget,
    );
    expect(find.byType(Slider), findsNothing);
    expect(find.text('Reprendre'), findsOneWidget);
    expect(
      tester.widget<RoutePreview>(find.byType(RoutePreview)).lines,
      same(copy.lines),
    );
  });

  testWidgets('a fully hidden ride cannot be shared on a narrow phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.6)),
          child: child!,
        ),
        home: ClubCopyScreen(trace: _track([0, 1, 2]), breaks: const []),
      ),
    );
    expect(find.text('Aucun tronçon à partager'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Continuer'))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
}
