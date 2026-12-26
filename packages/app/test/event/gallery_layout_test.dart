import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_images_bloc.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_images_event.dart';
import 'package:hollybike/event/fragments/details/event_details_images.dart';
import 'package:hollybike/event/widgets/images/event_image_with_loader.dart';
import 'package:hollybike/image/bloc/image_list_state.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

class _Images extends Fake implements EventImagesBloc {
  @override
  final ImageListState state;
  _Images(List<EventImage> images)
    : state = ImageListState(
        images: images,
        hasMore: false,
        status: EventImagesStatus.success,
      );
  @override
  void add(EventImagesEvent event) {}
  @override
  Stream<ImageListState> get stream => Stream.value(state);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  for (final (width, scale) in [(390, 1.0), (320, 2.0)]) {
    testWidgets('Galerie · 16 photos · $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 780);
      addTearDown(tester.view.reset);
      final dir = Platform.environment['HB_DEMO'];
      final images = <EventImage>[];
      await tester.runAsync(() async {
        final placeholder = await rootBundle.load(
          'assets/images/placeholder_event_image_summer.jpg',
        );
        for (int i = 0; i < 16; i++) {
          final bytes = dir == null
              ? placeholder.buffer.asUint8List()
              : File('$dir/e${1000 + i}').readAsBytesSync();
          final codec = await ui.instantiateImageCodec(bytes, targetWidth: 300);
          final photo = (await codec.getNextFrame()).image;
          codec.dispose();
          final url = 'https://demo.invalid/photo/$i';
          imageCache.putIfAbsent(
            CachedNetworkImageProvider(url, cacheKey: url),
            () => OneFrameImageStreamCompleter(
              Future.value(ImageInfo(image: photo)),
            ),
          );
          images.add(
            EventImage(
              id: i,
              key: url,
              url: url,
              size: bytes.length,
              width: photo.width,
              height: photo.height,
            ),
          );
        }
      });
      final key = GlobalKey();
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var tapped = false;
      final theme = scale == 1 ? HollyTheme.dark : HollyTheme.light;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: theme,
            debugShowCheckedModeBanner: false,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              backgroundColor: theme.colorScheme.primary,
              body: BlocProvider<EventImagesBloc>.value(
                value: _Images(images),
                child: NestedScrollView(
                  controller: controller,
                  headerSliverBuilder: (context, _) => [
                    SliverOverlapAbsorber(
                      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                        context,
                      ),
                      sliver: const SliverToBoxAdapter(child: SizedBox()),
                    ),
                  ],
                  body: EventDetailsImages(
                    eventId: 15,
                    scrollController: controller,
                    isParticipating: true,
                    onAddPhotos: () => tapped = true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('16 photos'), findsOneWidget);
      expect(find.byIcon(Icons.threed_rotation_rounded), findsNothing);
      expect(find.text('Ajouter des photos'), findsNothing);
      expect(find.text('Ajouter'), findsOneWidget);
      await tester.tap(find.text('Ajouter'));
      expect(tapped, isTrue);
      await capture(tester, key, 'galerie-$width');
      final last = find.byWidgetPredicate(
        (w) => w is EventImageWithLoader && w.image.id == 15,
      );
      await tester.scrollUntilVisible(
        last,
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(last, findsOneWidget);
      expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    });
  }
}
