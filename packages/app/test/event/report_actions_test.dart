import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_image_details_bloc.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/widgets/details/event_details_actions_menu.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:hollybike/image/type/event_image_details.dart';
import 'package:hollybike/image/widgets/image_gallery/image_gallery_bottom_modal.dart';
import 'package:hollybike/profile/widgets/profile_banner/profile_banner.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

class _Images extends Fake implements ImageRepository {
  final requests = <int, Completer<EventImageDetails>>{};

  @override
  Future<EventImageDetails> getImageDetails(int imageId) {
    final request = Completer<EventImageDetails>();
    requests[imageId] = request;
    return request.future;
  }

  void respond(int id, {required bool own}) {
    requests[id]!.complete(
      EventImageDetails(
        isOwner: own,
        owner: MinimalUser.empty().copyWith(username: 'Camille'),
        event: MinimalEvent.empty().copyWith(name: 'Tour du lac'),
        takenDateTime: null,
        uploadDateTime: DateTime(2026, 12, 16),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    testWidgets('Menus de signalement · ${width.toInt()} px · texte ×$scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 760);
      addTearDown(tester.view.reset);
      final client = DioClient();
      final reports = <RequestOptions>[];
      client.dio.interceptors.clear();
      client.addInterceptor(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            reports.add(request);
            if (request.data['kind'] == 'event' && reports.length == 1) {
              handler.reject(DioException(requestOptions: request));
              return;
            }
            handler.resolve(Response(requestOptions: request, statusCode: 202));
          },
        ),
      );
      addTearDown(client.dio.close);
      final key = GlobalKey();
      Future<void> render(Widget child) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: RepositoryProvider.value(
              value: client,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: scale == 1 ? HollyTheme.dark : HollyTheme.light,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: scale > 1,
                  ),
                  child: child!,
                ),
                home: Scaffold(body: child),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      Future<void> choose(String tooltip, String title) async {
        expect(find.textContaining('Signaler'), findsNothing);
        await tester.tap(find.byTooltip(tooltip));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        await capture(
          tester,
          key,
          'menu-${width.toInt()}-${tooltip.endsWith("profil") ? "profil" : "sortie"}',
        );
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        expect(find.byType(RideSheetHeader), findsOneWidget);
        expect(find.text(title), findsOneWidget);
      }

      Future<void> select(String label) async {
        final reason = find.text(label);
        await tester.ensureVisible(reason);
        await tester.pumpAndSettle();
        await tester.tap(reason);
        await tester.pumpAndSettle();
        expect(reports, isEmpty);
      }

      Future<void> send(String kind, int target, String label) async {
        final submit = find.widgetWithText(
          FilledButton,
          'Envoyer le signalement',
        );
        expect(tester.widget<FilledButton>(submit).onPressed, isNull);
        expect(
          find.descendant(
            of: find.byType(RideSheetHeader),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('administrateurs de votre association'),
          findsOneWidget,
        );
        await select('Autre abus');
        await select('Spam ou fraude');
        await tester.tap(submit);
        await tester.pumpAndSettle();
        if (kind == 'event') {
          expect(reports, hasLength(1));
          expect(find.textContaining('Échec de l’envoi'), findsOneWidget);
          final selected = find.widgetWithText(
            RideSheetOption,
            'Spam ou fraude',
          );
          expect(tester.widget<RideSheetOption>(selected).selected, isTrue);
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(reports, hasLength(2));
          expect(reports.first.data, reports.last.data);
        } else {
          expect(reports, hasLength(1));
        }
        expect(submit, findsNothing);
        expect(reports.last.path, '/reports');
        expect(reports.last.method, 'POST');
        expect(reports.last.data, {
          'kind': kind,
          'target': target,
          'reason': 'spam',
        });
        reports.clear();
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      }

      var edited = false;
      Widget event({bool joined = false, bool organizer = false}) => Align(
        alignment: Alignment.topRight,
        child: EventDetailsActionsMenu(
          eventId: 18,
          eventName: 'Les cols',
          status: EventStatusState.scheduled,
          isOwner: organizer,
          isJoined: joined,
          isOrganizer: organizer,
          hasImage: false,
          onEdit: () => edited = true,
        ),
      );
      await render(event());
      await choose('Actions de la sortie', 'Signaler cette sortie');
      await select('Atteinte à la vie privée');
      await tester.ensureVisible(find.text('Annuler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(reports, isEmpty);
      await render(event(joined: true));
      await choose('Actions de la sortie', 'Signaler cette sortie');
      await send('event', 18, 'Les cols');
      await render(event(joined: true, organizer: true));
      await tester.tap(find.byTooltip('Organiser'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Signaler'), findsNothing);
      expect(find.text('Ajouter une image'), findsOneWidget);
      await tester.tap(find.text('Modifier la sortie'));
      await tester.pumpAndSettle();
      expect(edited, isTrue);

      final member = MinimalUser.empty().copyWith(id: 42, username: 'Camille');
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/images/placeholder_profile_picture.jpg'),
          tester.element(find.byType(Scaffold)),
        ),
      );
      await render(ProfileBanner(profile: member, onBack: () {}));
      await tester.pumpAndSettle();
      await capture(tester, key, 'profil-${width.toInt()}');
      await choose('Actions du profil', 'Signaler ce profil');
      await send('user', 42, 'Camille');
      await render(
        ProfileBanner(profile: member, canEdit: true, onSettings: () {}),
      );
      expect(find.byTooltip('Actions du profil'), findsNothing);
      expect(find.byTooltip('Paramètres'), findsOneWidget);

      final repository = _Images();
      final bloc = EventImageDetailsBloc(imageRepository: repository);
      addTearDown(bloc.close);
      Future<void> photo(int id) => render(
        BlocProvider.value(
          value: bloc,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ImageGalleryBottomModal(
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
      );
      final flag = find.byTooltip('Signaler cette photo');
      await photo(1);
      expect(flag, findsNothing);
      await photo(2);
      repository.respond(2, own: false);
      await tester.pumpAndSettle();
      repository.respond(1, own: true);
      await tester.pumpAndSettle();
      expect(find.textContaining('Signaler'), findsNothing);
      expect(flag, findsOneWidget);
      expect(find.text('Supprimer'), findsNothing);
      await capture(tester, key, 'photo-${width.toInt()}');
      await tester.tap(flag);
      await tester.pumpAndSettle();
      expect(find.text('Signaler cette photo'), findsOneWidget);
      await send('photo', 2, 'Photo n° 2 de Camille · Tour du lac');
      await photo(3);
      expect(flag, findsNothing);
      repository.respond(3, own: true);
      await tester.pumpAndSettle();
      expect(flag, findsNothing);
      expect(find.text('Supprimer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
