import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/journey/film/film_export.dart';
import 'package:hollybike/journey/film/film_map.dart';
import 'package:hollybike/journey/film/film_painter.dart';
import 'package:hollybike/journey/film/film_path.dart';
import 'package:hollybike/journey/film/film_screen.dart';
import 'package:hollybike/journey/film/film_service.dart';
import 'package:hollybike/journey/film/film_terrain.dart';
import 'package:hollybike/journey/film/ride_film.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const _line =
    '{"type":"LineString","coordinates":[[5,45],[5.01,45],[5.02,45]]}';
List<Sample> route() => filmLine((_line, false));

const _berryClub = Association(
  id: 8,
  name: 'Les Virages',
  status: 'Enabled',
  day: {'accent': '#8d2457', 'action': '#a0254c'},
);

// This palette contains only pinks (red >= blue >= green). Detect a stock
// teal or orange drawing anywhere, allowing for rasterizer rounding.
Future<void> expectBerryFrame(RideFilm film, double time) async {
  final frame = await FilmPainter(film, time).frame();
  expect((frame.width, frame.height), (720, 1280));
  final buffer = await frame.toByteData(format: ui.ImageByteFormat.rawRgba);
  frame.dispose();
  final rgba = buffer!.buffer.asUint8List();
  for (var i = 0; i < rgba.length; i += 4) {
    if (rgba[i + 1] > rgba[i + 2] + 4 || rgba[i + 2] > rgba[i] + 4) {
      fail(
        'Unexpected pixel at ${i ~/ 4} in frame $time: ${rgba.sublist(i, i + 4)}',
      );
    }
  }
}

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

class _Account extends Fake implements AuthPersistence {
  AuthSession? user = AuthSession(
    token: '',
    refreshToken: '',
    host: 'https://demo.invalid',
    deviceId: 'film',
    email: 'rider@example.invalid',
  );
  @override
  Future<AuthSession?> get currentSession async => user;
}

class FakeFilm implements FilmService {
  bool fail = false;
  int checks = 0;
  @override
  Future<bool> current(RideFilm film) async {
    checks++;
    return false;
  }

  bool empty = false;
  @override
  Future<Manifest> manifest() async {
    if (fail) throw const FormatException();
    return {'revision': '123456789'};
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

  testWidgets(
    'Le film reprend la signature, les couleurs et le petit logo du club',
    (tester) async {
      const club = Association(
        id: 8,
        name: 'Les Virages',
        status: 'Enabled',
        tagline: 'En route',
        picture: 'https://demo.invalid/large',
        compactLogo: 'https://demo.invalid/badge',
        day: {'accent': '#8d4558', 'action': '#99563f'},
        night: {'accent': '#bb8f9b', 'action': '#c38e7c'},
      );
      final auth = _Account();
      final client = DioClient(authPersistence: auth);
      addTearDown(client.dio.close);
      final green = img.encodePng(
        img.Image(width: 32, height: 32)..clear(img.ColorRgb8(0, 255, 0)),
      );
      final media = MockClient((req) async {
        if (req.url.path != '/badge') return http.Response('', 404);
        return http.Response.bytes(green, 200);
      });
      final service = http.runWithClient(
        () => FilmService(client, auth.user!.key, 1, club: club),
        () => media,
      );
      addTearDown(service.close);
      await tester.runAsync(() async {
        final film = await service.prepare({
          'revision': 'v1',
          'title': 'Lac',
          'start': 100,
          'participants': 1,
          'credits': ['Camille'],
          'avatars': [club.compactLogo],
          'routes': [],
          'tracks': [],
          'photos': [],
        });
        addTearDown(film.dispose);
        expect(film.brand?.logo, isNotNull);
        expect(film.brand?.name, club.name);
        expect(film.brand?.tagline, club.tagline);
        final night = HollyTheme.forClub(Brightness.dark, club).colorScheme;
        final day = HollyTheme.forClub(Brightness.light, club).colorScheme;
        expect(film.palette?.night.copper, night.copper);
        expect(film.palette?.night.secondary, night.secondary);
        expect(film.palette?.day.secondary, day.secondary);
        expect(film.palette?.day.copper, day.copper);
        final frame = await FilmPainter(film, 1).frame();
        expect((frame.width, frame.height), (720, 1280));
        // The club logo and supplied portrait keep their original pixels.
        final bytes = await frame.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        for (final (x, y) in [(82, 98), (80, 1128)]) {
          expect(bytes!.getUint32(4 * (y * frame.width + x)), 0x00ff00ff);
        }
        frame.dispose();
      });
    },
  );

  testWidgets(
    'Une palette seule habille le film sans changer la signature HollyBike',
    (tester) async {
      final auth = _Account();
      final client = DioClient(authPersistence: auth);
      addTearDown(client.dio.close);
      final service = http.runWithClient(
        () => FilmService(client, auth.user!.key, 1, club: _berryClub),
        () => MockClient(
          (req) async => req.url.path == '/route'
              ? http.Response(
                  '''{"type":"LineString","coordinates":[[5.002,45],[5,45.006],
                  [5.004,45.009],[5.013,45.01],[5.019,45.014],[5.028,45.01],
                  [5.032,45.005],[5.027,44.999],[5.022,45],[5.014,44.996],
                  [5.009,44.997]]}''',
                  200,
                )
              : http.Response('', 404),
        ),
      );
      addTearDown(service.close);
      final film = await tester.runAsync(
        () => service.prepare({
          'revision': 'v1',
          'title': 'Le tour du lac',
          'start': DateTime(2026, 9, 12).millisecondsSinceEpoch,
          'participants': 3,
          'credits': ['Camille', 'Léa', 'Sam'],
          'routes': ['https://demo.invalid/route'],
          'tracks': [],
          'photos': [],
        }),
      );
      addTearDown(film!.dispose);
      expect(film.brand, isNull);
      expect(film.path.legs, hasLength(1));
      expect(film.palette?.night.isClub, isTrue);
      expect(
        film.palette?.day.secondary,
        HollyTheme.forClub(Brightness.light, _berryClub).colorScheme.secondary,
      );
      await tester.runAsync(() async {
        await expectBerryFrame(film, 2);
        await expectBerryFrame(film, 12);
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: CustomPaint(painter: FilmPainter(film, 2)),
        ),
      );
      await capture(tester, key, 'film-club');
    },
  );

  testWidgets(
    'a street shot exports even when the group crosses the edge of the frame',
    (tester) async {
      final leg = route();
      final riders = [
        for (var i = 0; i < 6; i++)
          [
            for (final fix in leg)
              (xy: fix.xy + Offset(0, i * .0000025), at: fix.at * 80 + i * 250),
          ],
      ];
      final path = FilmPath([leg], riders);
      final start = path.focus(0);
      final district = FilmDistrict(
        start,
        [
          FilmRoad([start, path.focus(.1)], true),
        ],
        [
          FilmBuilding(
            [
              start,
              start + const Offset(.007, 0),
              start + const Offset(0, .01),
            ],
            9,
            0,
          ),
        ],
      );
      final flat = img.encodePng(img.Image(width: 256, height: 256));
      final film = RideFilm(
        revision: 'street',
        title: 'Valloire',
        date: '18 juillet',
        credits: const ['A', 'B', 'C', 'D', 'E', 'F'],
        participants: 6,
        path: path,
        terrain: buildTerrain((
          path,
          {for (final tile in terrainTiles(path)) tile: flat},
        )),
        palette: (
          day: HollyTheme.forClub(Brightness.light, _berryClub).colorScheme,
          night: HollyTheme.forClub(Brightness.dark, _berryClub).colorScheme,
        ),
        shots: const [],
        trackOwners: const [0, 1, 2, 3, 4, 5],
        map: FilmMap([], [district, FilmDistrict(path.focus(1), [], [])]),
      );
      await tester.runAsync(() async {
        for (final second in [5.1, 7.0, 8.5, 9.25, 7.0]) {
          await expectBerryFrame(film, second);
        }
      });
    },
  );

  test(
    'street passes require nearby buildings and preserve distance after a seek',
    () {
      final path = FilmPath([route()], []);
      final district = FilmDistrict(
        path.focus(0),
        [
          FilmRoad([path.focus(0), path.focus(.1)], true),
        ],
        [
          FilmBuilding([path.focus(0), path.focus(.01), path.focus(.02)], 7, 0),
        ],
      );
      final film = RideFilm(
        revision: 'street',
        title: 'Valloire',
        date: '18 juillet',
        credits: const [],
        participants: 0,
        path: path,
        terrain: null,
        shots: const [],
        map: FilmMap([], [district, FilmDistrict(path.focus(1), [], [])]),
      );
      expect(film.departure, greaterThan(0));
      expect(film.arrival, 0);
      expect(film.timeAt(film.departure), greaterThan(3));
      for (final p in [0.0, .1, film.departure, .75, .25, 1.0]) {
        expect(
          film.moment(RideFilm.opening + film.timeAt(p)).progress,
          closeTo(p, 1e-8),
        );
      }
    },
  );

  testWidgets(
    'a missing asset never shifts the cast, camera or photo credits',
    (tester) async {
      final auth = _Account();
      final client = DioClient(authPersistence: auth);
      addTearDown(client.dio.close);
      final image = await tester.runAsync(
        () => rootBundle.load('assets/images/placeholder_profile_picture.jpg'),
      );
      final media = MockClient((req) async {
        switch (req.url.path) {
          case '/portrait':
            return http.Response.bytes(image!.buffer.asUint8List(), 200);
          case '/route':
            return http.Response(_line, 200);
          case '/track':
            return http.Response(
              '''{"type":"Feature","geometry":$_line,
          "properties":{"coordTimes":["2026-01-01T10:00:00Z","2026-01-01T10:01:00Z","2026-01-01T10:02:00Z"]}}''',
              200,
            );
          default:
            return http.Response('', 404);
        }
      });
      final service = http.runWithClient(
        () => FilmService(client, auth.user!.key, 1),
        () => media,
      );
      addTearDown(service.close);
      const base = 'https://demo.invalid';
      final film = await tester.runAsync(
        () => service.prepare({
          'revision': 'v1',
          'title': 'Lac',
          'start': 100,
          'participants': 12,
          'credits': List.generate(12, (i) => 'Pilote $i'),
          'avatars': [null, '$base/portrait', ...List.filled(10, null)],
          'cover': '$base/portrait',
          'routes': ['$base/broken', '$base/route'],
          'stages': ['A', 'B'],
          'tracks': ['$base/broken', ...List.filled(10, '$base/track')],
          'trackOwners': List.generate(11, (i) => i),
          'photos': [
            {'url': '$base/broken', 'owner': 3},
            {'url': '$base/portrait', 'owner': 7, 'lon': 5.01, 'lat': 45},
          ],
        }),
      );
      expect(film, isNotNull);
      addTearDown(film!.dispose);
      expect(film.brand, isNull);
      expect(film.palette, isNull);
      expect(film.incomplete, isTrue);
      expect(film.stages, ['B']);
      expect(film.credits.length, 12);
      expect(film.avatars[0], isNull);
      expect(film.avatars[1], isNotNull);
      expect(film.cover, isNotNull);
      expect(film.trackOwners, List.generate(10, (i) => i + 1));
      expect(film.path.riders.length, 10);
      expect(film.shots.single.owner, 7);
      expect(film.shots.single.stop, closeTo(.5, .001));
      auth.user = null;
      await expectLater(service.current(film), throwsStateError);
    },
  );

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
      final album = FilmShot(image: image, owner: 0);
      final film = cut(
        shots: [
          FilmShot(
            image: image,
            owner: 0,
            pin: (progress: .5, local: Offset.zero),
          ),
          album,
        ],
      );
      expect(film.moment(5).progress, 0);
      expect(film.moment(14).shot, 0);
      expect(film.moment(15).progress, .5);
      expect(film.moment(25).shot, 1);
      expect(film.moment(25).progress, 1);
      expect(film.moment(film.recap + .2).shot, isNull);
      expect(cut().seconds, 32);
      expect(cut(empty: true, shots: [album]).seconds, 30);
      expect(cut(count: 100, shots: List.filled(8, album)).seconds, 60);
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
    'gallery photos stay in compact bubbles in playback and exported frames',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      final bends = filmLine((
        '''{"type":"LineString","coordinates":[[5,45],[5.01,45.01],
        [5.016,45.011],[5.019,45.014],[5.025,45.014],[5.032,45.02],
        [5.038,45.021],[5.04,45.025],[5.049,45.028],[5.051,45.03]]}''',
        false,
      ));
      final path = FilmPath([bends], [bends, bends, bends]);
      final pin = path.photoPin(world(5.025, 45.014))!;
      final picture = await tester.runAsync(() async {
        final bytes = await rootBundle.load(
          'assets/images/placeholder_event_image_summer.jpg',
        );
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
          targetWidth: 448,
        );
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        return image;
      });
      addTearDown(picture!.dispose);
      final film = RideFilm(
        title: 'Tour du lac',
        date: '12 septembre 2026',
        credits: const ['Camille', 'Léa', 'Sam'],
        revision: 'demo',
        stages: const ['Les balcons du lac'],
        trackOwners: const [0, 1, 2],
        participants: 3,
        path: path,
        terrain: null,
        shots: [FilmShot(image: picture, pin: pin, owner: 0)],
      );
      final key = GlobalKey();
      final time =
          RideFilm.opening + film.flight * pin.progress + film.exposure / 2;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: CustomPaint(painter: FilmPainter(film, time)),
        ),
      );
      await capture(tester, key, 'film-bubble');

      // Use a sentinel colour to measure the visible photo area, without
      // depending on font rendering or a device-specific golden file.
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(const Color(0xffff00ff), BlendMode.src);
      final recording = recorder.endRecording();
      final portrait = recording.toImageSync(120, 200);
      recording.dispose();
      addTearDown(portrait.dispose);
      final marked = cut(
        shots: [
          FilmShot(
            image: portrait,
            pin: (progress: .5, local: Offset.zero),
            owner: 0,
          ),
          FilmShot(image: portrait),
        ],
      );
      Future<int> pixels(double seconds) async {
        final frame = await FilmPainter(marked, seconds).frame();
        final bytes = await frame.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        final data = bytes!.buffer.asUint8List();
        var count = 0;
        for (var i = 0; i < data.length; i += 4) {
          if (data[i] > 170 && data[i + 1] < 60 && data[i + 2] > 170) count++;
        }
        frame.dispose();
        return count;
      }

      await tester.runAsync(() async {
        expect(await pixels(2), 0); // No gallery fallback as a cover.
        expect(await pixels(14.5), inInclusiveRange(20000, 110000));
        expect(await pixels(25), inInclusiveRange(20000, 110000));
      });
    },
  );

  testWidgets(
    'a changed montage aborts before starting the encoder, cancel removes temporary frames',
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

  for (final (width, height, scale) in [
    (360.0, 740.0, 1.0),
    (320.0, 580.0, 1.65),
    (720.0, 360.0, 1.0),
  ]) {
    testWidgets(
      'film player, direct export, error and empty state at $width x $height',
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
        expect(find.text('Mes autorisations'), findsNothing);
        if (width == 360) {
          await tester.tap(find.text('Exporter en MP4'));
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
        expect(find.text('Mes autorisations'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
