import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/film/film_consent.dart';
import 'package:hollybike/journey/film/film_export.dart';
import 'package:hollybike/journey/film/film_painter.dart';
import 'package:hollybike/journey/film/film_path.dart';
import 'package:hollybike/journey/film/film_screen.dart';
import 'package:hollybike/journey/film/film_service.dart';
import 'package:hollybike/journey/film/film_terrain.dart';
import 'package:hollybike/journey/film/ride_film.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const _line =
    '{"type":"LineString","coordinates":[[5,45],[5.01,45],[5.02,45]]}';
List<Sample> route() => filmLine((_line, false));

RideFilm cut({
  List<FilmShot> shots = const [],
  bool empty = false,
  int count = 3,
}) => RideFilm(
  title: 'Boucle du lac · Un parcours particulièrement long au cœur de la montagne',
  date: '12 septembre 2026',
  credits: List.generate(count, (i) => 'Motard $i'),
  revision: '123456789',
  participants: count,
  path: FilmPath(empty ? [] : [route()], []),
  terrain: null,
  shots: shots,
);

class FakeFilm implements FilmService {
  Map<String, bool> consent = {
    'photos': false,
    'track': false,
    'credit': false,
  };
  bool fail = false;
  int checks = 0;
  @override
  Future<bool> current(RideFilm film) async {
    checks++;
    return false;
  }

  bool empty = false;
  @override
  Future<Manifest> manifest([Map<String, bool>? change]) async {
    if (fail) throw const FormatException();
    if (change != null) consent = change;
    return {'revision': '123456789', 'consent': consent, 'publicPhotos': true};
  }

  @override
  Future<RideFilm> prepare(Manifest data) async => cut(empty: empty);
  @override
  void close() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  loadVisualFonts();

  test(
    'geotagged photos use the closest segment, never an inter-stage jump',
    () {
      final second = filmLine((_line.replaceAll('45', '46'), false));
      final path = FilmPath([route(), second], []);
      expect(path.length, closeTo(3100, 50));
      expect(path.photoAt(world(5.01, 45)), closeTo(.25, .01));
      expect(path.photoAt(world(5.01, 46)), closeTo(.75, .01));
      expect(path.photoAt(world(5.01, 45.5)), isNull);
      expect(path.cursor(.8).$1, 1);
      expect(terrainTiles(path).length, inInclusiveRange(1, 9));
    },
  );

  test('only timestamped riders appear, with no interpolation over missing minutes', () {
    expect(filmLine((_line, true)), isEmpty);
    final track = filmLine((
      '''{"type":"Feature","geometry":$_line,
      "properties":{"coordTimes":["2026-01-01T10:00:00Z","2026-01-01T10:01:00Z","2026-01-01T10:12:00Z"]}}''',
      true,
    ));
    final later = track.map((s) => (xy: s.xy, at: s.at + 30000)).toList();
    final path = FilmPath([], [track, later]);
    expect(terrainTiles(path), isEmpty);
    expect(path.riderAt(later, 0), isNull);
    expect(path.riderAt(track, .03), isNotNull);
    expect(path.riderAt(track, .6), isNull);
    expect(path.riderAt(track, 1), isNull);
    expect(path.riderAt(later, 1), isNotNull);
  });

  testWidgets(
    'timeline holds on location, closes with unlocated images and stays within 30–60 seconds',
    (tester) async {
      final pic = ui.PictureRecorder();
      ui.Canvas(pic);
      final picture = pic.endRecording();
      final image = picture.toImageSync(1, 1);
      picture.dispose();
      addTearDown(image.dispose);
      final film = cut(
        shots: [(image: image, stop: .5), (image: image, stop: null)],
      );
      expect(film.moment(5).progress, 0);
      expect(film.moment(14).shot, 0);
      expect(film.moment(15).progress, .5);
      expect(film.moment(25).shot, 1);
      expect(film.moment(25).progress, 1);
      expect(film.moment(film.recap + .2).shot, isNull);
      expect(cut().seconds, 32);
      expect(cut(empty: true, shots: [(image: image, stop: null)]).seconds, 30);
      expect(
        cut(
          count: 100,
          shots: List.filled(8, (image: image, stop: .3)),
        ).seconds,
        60,
      );
      await tester.runAsync(() async {
        for (final t in [1.0, 12.0, 14.0, 26.0, 30.0, 36.0]) {
          final frame = await FilmPainter(film, t).frame();
          expect((frame.width, frame.height), (720, 1280));
          frame.dispose();
        }
      });
    },
  );

  testWidgets(
    'a revoked grant aborts before starting the encoder, cancel removes temporary frames',
    (tester) async {
      const channel = MethodChannel('com.hollybike/film');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      final encoder = FilmExport();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'frame') {
          expect((call.arguments as Uint8List).length, 720 * 1280 * 4);
          encoder.cancelled = true;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      expect(
        await encoder.save(cut(), current: () async => false, progress: (_) {}),
        ExportResult.changed,
      );
      expect(calls, isEmpty);
      final res = await tester.runAsync(
        () => encoder.save(cut(), current: () async => true, progress: (_) {}),
      );
      expect(res, ExportResult.cancelled);
      expect(calls, ['start', 'frame', 'close']);
    },
  );

  testWidgets('private album cannot be enabled in the film sheet', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FilmConsentSheet(
            consent: {'photos': false, 'track': false, 'credit': false},
            publicPhotos: false,
          ),
        ),
      ),
    );
    final switches = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .toList();
    expect(switches.first.onChanged, isNull);
    expect(switches.every((s) => !s.value), isTrue);
  });

  for (final (width, height, scale) in [
    (360.0, 740.0, 1.0),
    (320.0, 580.0, 1.65),
    (720.0, 360.0, 1.0),
  ]) {
    testWidgets(
      'film player, permission edit, error and empty state at $width x $height',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, height);
        addTearDown(tester.view.reset);
        final api = FakeFilm();
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: width == 320 ? HollyTheme.light : HollyTheme.dark,
              debugShowCheckedModeBanner: false,
              builder: (_, child) => MediaQuery(
                data: MediaQueryData(
                  size: Size(width, height),
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: FilmScreen(service: api),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Exporter en MP4'), findsOneWidget);
        await capture(tester, key, 'film-player-${width.toInt()}');
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Mes autorisations'));
        await tester.tap(find.text('Mes autorisations'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Mon pseudo'));
        await tester.tap(find.text('Mon pseudo'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Enregistrer mes choix'));
        await tester.tap(find.text('Enregistrer mes choix'));
        await tester.pumpAndSettle();
        expect(api.consent, {'photos': false, 'track': false, 'credit': true});
        if (width == 360) {
          await tester.tap(find.text('Exporter en MP4'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Créer le MP4'));
          await tester.pumpAndSettle();
          expect(api.checks, 1);
          expect(find.textContaining('Le contenu a changé.'), findsOneWidget);
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
        }
        api.fail = true;
        await tester.tap(find.byTooltip('Actualiser le montage'));
        await tester.pumpAndSettle();
        expect(find.text('Exporter en MP4'), findsNothing);
        api.fail = false;
        api.empty = true;
        await tester.ensureVisible(find.text('Réessayer'));
        await tester.tap(find.text('Réessayer'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Aucun tracé'), findsOneWidget);
        expect(find.text('Mes autorisations'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
