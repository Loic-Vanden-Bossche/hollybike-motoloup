import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_image_details_bloc.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:hollybike/image/type/event_image_details.dart';
import 'package:hollybike/image/widgets/image_gallery/image_gallery_bottom_modal.dart';
import 'package:hollybike/journey/widgets/photo_passage.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

class _Events extends Fake implements EventApi {
  final requests = <int>[];

  @override
  Future<EventDetails> getEventDetails(int eventId) async {
    requests.add(eventId);
    final details = EventDetails.empty();
    return details.copyWith(
      event: details.event.copyWith(
        id: eventId,
        status: EventStatusState.finished,
      ),
      journeySteps: [
        if (eventId == 42)
          EventJourneyStep.fromJson({
            'id': 5,
            'journey_id': 9,
            'position': 1,
            'is_current': false,
            'journey': {'id': 9, 'file': 'https://demo.invalid/step'},
          }),
      ],
    );
  }
}

class _Photos extends Fake implements ImageRepository {
  final first = Completer<EventImageDetails>();

  @override
  Future<EventImageDetails> getImageDetails(int imageId) async =>
      imageId == 1 ? first.future : details(imageId);

  EventImageDetails details(int id) => EventImageDetails(
    isOwner: false,
    owner: MinimalUser.empty().copyWith(username: 'Camille'),
    event: MinimalEvent.empty().copyWith(
      id: id == 5 ? 43 : 42,
      name: 'Tour du lac',
      status: id == 4 ? EventStatusState.now : EventStatusState.finished,
    ),
    position: id == 3
        ? null
        : Position.fromJson({
            'latitude': 45.0 + id / 100,
            'longitude': 6.0,
            'place_type': 'village',
          }),
    takenDateTime: DateTime(2026, 12, 16, id),
    uploadDateTime: DateTime(2026, 12, 17),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  testWidgets('La 3D suit la photo affichée, uniquement dans les détails', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.reset);
    final events = _Events();
    final repository = EventRepository(eventApi: events);
    final photos = _Photos();
    final bloc = EventImageDetailsBloc(imageRepository: photos);
    addTearDown(bloc.close);
    final key = GlobalKey();
    Future<void> show(int id, {bool visible = true}) async {
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: RepositoryProvider.value(
            value: repository,
            child: BlocProvider.value(
              value: bloc,
              child: MaterialApp(
                theme: HollyTheme.light,
                debugShowCheckedModeBanner: false,
                home: Scaffold(
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: ImageGalleryBottomModal(
                      visible: visible,
                      image: EventImage(
                        id: id,
                        key: 'photo-$id',
                        url: 'https://demo.invalid/$id',
                        size: 120000,
                        width: 640,
                        height: 480,
                      ),
                      onImageDeleted: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    final button = find.text('Revivre ce passage en 3D');
    await show(1, visible: false);
    await show(2, visible: false);
    await tester.pumpAndSettle();
    expect(events.requests, isEmpty);
    expect(button, findsNothing);
    await show(2);
    photos.first.complete(photos.details(1));
    await tester.pumpAndSettle();
    expect(events.requests, [42]);
    expect(button, findsOneWidget);
    final passage = tester.widget<PhotoPassage>(find.byType(PhotoPassage));
    expect(passage.photo.id, 2);
    expect(passage.photo.position.latitude, 45.02);
    expect(passage.photo.takenDateTime, DateTime(2026, 12, 16, 2));
    await capture(tester, key, 'photo-passage');
    for (final id in [3, 4, 5]) {
      await show(id);
      await tester.pumpAndSettle();
      expect(button, findsNothing);
    }
    expect(events.requests, [42, 43]);
  });

  test(
    'La sortie déjà ouverte fournit les étapes sans deuxième requête',
    () async {
      final events = _Events();
      final repository = EventRepository(eventApi: events);
      final sub = repository.eventDetailsStream(42).listen((_) {});
      addTearDown(sub.cancel);
      final current = await repository.fetchEventDetails(42);
      expect(await repository.currentOrFetchEventDetails(42), same(current));
      expect(events.requests, [42]);
    },
  );
}
