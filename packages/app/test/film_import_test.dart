import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/images/event_image_picker_modal.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/journey/film/film_photos.dart';
import 'package:hollybike/journey/film/film_screen.dart';
import 'package:hollybike/journey/film/film_service.dart';
import 'package:hollybike/journey/film/ride_film.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'ride_film_test.dart' show FakeFilm, cut;

class _Downloader extends Fake implements Downloader {}

class _Events extends Fake implements EventRepository {}

class _Images extends Fake implements ImageRepository {
  final uploaded = <(int, int, bool)>[];

  @override
  Future<void> uploadEventImages(
    int eventId,
    List<File> images, {
    required bool shareLocation,
  }) async {
    uploaded.add((eventId, images.length, shareLocation));
  }
}

class _Film extends FakeFilm {
  final images = _Images();
  var reads = 0;
  bool allowed = true;
  int? member = 3;

  @override
  int get event => 42;

  @override
  Future<Manifest> manifest() async {
    reads++;
    if (!allowed) {
      final request = RequestOptions(path: '/events/42/film');
      throw DioException(
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: 403),
      );
    }
    empty = images.uploaded.isEmpty;
    return super.manifest();
  }

  @override
  Future<RideFilm> prepare(Manifest data) async {
    if (empty) return super.prepare(data);
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xff125748), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(12, 8);
    picture.dispose();
    return cut(empty: true, shots: [FilmShot(image: image)]);
  }

  @override
  Future<EventCallerParticipation?> participant() async => member == null
      ? null
      : EventCallerParticipation(
          userId: member!,
          role: EventRole.member,
          joinedDateTime: DateTime(2026),
          isImagesPublic: false,
          hasRecordedPositions: false,
          journey: null,
        );

  @override
  ImageRepository photoImports(Downloader downloader) => images;
}

class _Account extends Fake implements AuthPersistence {
  final user = AuthSession(
    token: '',
    refreshToken: '',
    host: 'https://demo.invalid',
    deviceId: 'film',
    email: 'rider@example.invalid',
  );
  bool active = true;
  @override
  Future<AuthSession?> get currentSession async => active ? user : null;
  @override
  Future<AuthSession?> find(SessionKey key) async =>
      key == user.key ? user : null;
  @override
  Future<AuthSession> fresh(AuthSession session) async => session;
}

void main() {
  final photo = File('assets/images/placeholder_event_image_spring.jpg')
      .absolute;

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t, _Film service) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<EventRepository>.value(value: _Events()),
          RepositoryProvider<Downloader>.value(value: _Downloader()),
        ],
        child: MaterialApp(
          theme: HollyTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: FilmScreen(
            service: service,
            onImport: (context) => importFilmPhotos(
              context,
              service,
              picker: (_) async => [photo],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final context = t.element(find.byType(FilmScreen));
    await t.runAsync(
      () => precacheImage(
        photoPreviewProvider(photo, PhotoPurpose.memories),
        context,
      ),
    );
  }

  testWidgets(
    'Film vide depuis l’accueil, annulation puis import et nouveau montage',
    (t) async {
      final service = _Film();
      await open(t, service);
      expect(find.text('Exporter en MP4'), findsNothing);
      await tap(t, find.text('Ajouter des photos'));
      expect(find.byType(EventImagePickerModal), findsOneWidget);
      expect(
        t
            .widget<PhotoImportOptions>(find.byType(PhotoImportOptions))
            .isImagesPublic,
        isFalse,
      );
      await tap(t, find.byTooltip('Fermer'));
      expect(service.reads, 1);
      expect(service.images.uploaded, isEmpty);
      await tap(t, find.text('Ajouter des photos'));
      await tap(t, find.text('Galerie'));
      await tap(t, find.byType(Checkbox));
      await tap(t, find.text('Ajouter 1 photo'));
      expect(service.images.uploaded, [(42, 1, false)]);
      expect(service.reads, 2);
      expect(find.byType(EventImagePickerModal), findsNothing);
      expect(find.text('Exporter en MP4'), findsOneWidget);
      expect(find.textContaining('1 photo'), findsOneWidget);
      expect(find.byTooltip('Ajouter des photos'), findsOneWidget);
    },
  );

  testWidgets('Changement de participant pendant la sélection, aucun envoi', (
    t,
  ) async {
    final service = _Film();
    await open(t, service);
    await tap(t, find.text('Ajouter des photos'));
    await tap(t, find.text('Galerie'));
    service.member = 4;
    await tap(t, find.text('Ajouter 1 photo'));
    expect(service.images.uploaded, isEmpty);
    expect(find.text('Participation indisponible.'), findsOneWidget);
    await tap(t, find.byTooltip('Fermer'));
    expect(
      find.textContaining('Aucune photo visible pour ce compte'),
      findsOneWidget,
    );
    expect(find.text('Ajouter des photos'), findsNothing);
    expect(service.reads, 1);
  });

  testWidgets(
    'Un refus de lecture du film ne propose ni import ni inscription',
    (t) async {
      final service = _Film()..allowed = false;
      await open(t, service);
      expect(
        find.textContaining('Aucune photo visible pour ce compte'),
        findsOneWidget,
      );
      expect(find.text('Ajouter des photos'), findsNothing);
      expect(find.text('Voir les inscriptions'), findsNothing);
      expect(service.images.uploaded, isEmpty);
    },
  );

  test('Les écritures du film restent liées au compte d’origine et sont annulées à la fermeture', () async {
    final account = _Account();
    final client = DioClient(authPersistence: account);
    addTearDown(client.dio.close);
    final service = FilmService(client, account.user.key, 42);
    final images = service.photoImports(_Downloader());
    final calls = <RequestOptions>[];
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          calls.add(request);
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {'isImagesPublic': false},
            ),
          );
        },
      ),
    );
    await images.updateImagesVisibility(42, false);
    expect(calls.single.extra[AuthInterceptor.sessionKey], account.user.key);
    account.active = false;
    await expectLater(
      images.updateImagesVisibility(42, true),
      throwsStateError,
    );
    account.active = true;
    service.close();
    await expectLater(
      images.updateImagesVisibility(42, true),
      throwsStateError,
    );
    expect(calls, hasLength(1));
  });
}
