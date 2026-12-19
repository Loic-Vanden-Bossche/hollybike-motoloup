/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../bloc/event_map_images/event_map_images_bloc.dart';
import '../../bloc/event_map_images/event_map_images_event.dart';
import '../../bloc/event_map_images/event_map_images_state.dart';
import '../../types/event_details.dart';
import '../../../journey/widgets/photo_passage.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_images_bloc/event_images_bloc.dart';
import 'package:hollybike/image/bloc/image_list_state.dart';
import 'package:hollybike/image/widgets/image_gallery/image_gallery.dart';
import 'package:hollybike/shared/widgets/loaders/themed_refresh_indicator.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';

import '../../../app/app_router.gr.dart';
import '../../bloc/event_images_bloc/event_images_event.dart';
import '../../widgets/details/event_details_scroll_wrapper.dart';

class EventDetailsImages extends StatelessWidget {
  final int eventId;
  final EventDetails? replay;
  final Widget? header;
  final ScrollController scrollController;
  final bool isParticipating;
  final void Function() onAddPhotos;

  const EventDetailsImages({
    super.key,
    required this.eventId,
    this.header,
    this.replay,
    required this.scrollController,
    required this.isParticipating,
    required this.onAddPhotos,
  });

  @override
  Widget build(BuildContext context) {
    return ThemedRefreshIndicator(
      onRefresh: () => _refreshImages(context),
      child: BlocBuilder<EventImagesBloc, ImageListState>(
        builder: (context, state) {
          final details = replay;
          final map =
              details != null &&
                  state.images.isNotEmpty &&
                  details.journeySteps.isNotEmpty
              ? context.watch<EventMapImagesBloc>().state
              : null;
          final places = {
            if (map is EventMapImagesLoaded)
              for (final p in map.images) p.id: p,
          };
          final imageCount = state.images.length;
          final bottomPadding =
              RideSpacing.section + MediaQuery.viewPaddingOf(context).bottom;

          return EventDetailsTabScrollWrapper(
            sliverChild: true,
            scrollViewKey: 'event_details_images_$eventId',
            child: SliverMainAxisGroup(
              slivers: [
                if (header != null) SliverToBoxAdapter(child: header),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      RideSpacing.inset,
                      0,
                      RideSpacing.inset,
                      RideSpacing.gap,
                    ),
                    child: _ImagesHeader(
                      imageCount: imageCount,
                      isParticipating: isParticipating,
                      onAddPhotos: onAddPhotos,
                    ),
                  ),
                ),
                ImageGallery(
                  scrollController: scrollController,
                  contentPadding: EdgeInsets.fromLTRB(
                    RideSpacing.inset,
                    0,
                    RideSpacing.inset,
                    bottomPadding,
                  ),
                  emptyPlaceholder: _buildPlaceholder(context),
                  errorMessage: state is ImageListPageLoadFailure
                      ? state.errorMessage
                      : null,
                  onRefresh: () => _refreshImages(context),
                  onLoadNextPage: () => _loadNextPage(context),
                  images: state.images,
                  overlay: (image) {
                    final place = places[image.id];
                    return details != null && place != null
                        ? PhotoPassage(
                            key: ValueKey(image.id),
                            details: details,
                            photo: place,
                          )
                        : null;
                  },
                  loading: state is ImageListPageLoadInProgress,
                  error: state is ImageListPageLoadFailure,
                  onImageTap: (image) {
                    context.router.push(
                      ImageGalleryViewRoute(
                        imageIndex: state.images.indexOf(image),
                        onLoadNextPage: () => _loadNextPage(context),
                        onRefresh: () => _refreshImages(context),
                        bloc: context.read<EventImagesBloc>(),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    return EmptyStatePlaceholder(
      title: "Aucune photo ajoutée sur cet évènement",
      actionLabel: isParticipating ? 'Ajouter des photos' : null,
      onAction: isParticipating ? onAddPhotos : null,
      subtitle: isParticipating
          ? null
          : "Rejoignez l'événement pour pouvoir partager des photos.",
    );
  }

  Future<void> _refreshImages(BuildContext context) {
    if (replay != null) {
      context.read<EventMapImagesBloc>().add(LoadEventMapImages());
    }
    context.read<EventImagesBloc>().add(RefreshEventImages());

    return context.read<EventImagesBloc>().firstWhenNotLoading;
  }

  void _loadNextPage(BuildContext context) {
    context.read<EventImagesBloc>().add(LoadEventImagesNextPage());
  }
}

class _ImagesHeader extends StatelessWidget {
  final int imageCount;
  final bool isParticipating;
  final VoidCallback onAddPhotos;

  const _ImagesHeader({
    required this.imageCount,
    required this.isParticipating,
    required this.onAddPhotos,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = imageCount == 1 ? '1 photo' : '$imageCount photos';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.photo_library_outlined,
                color: scheme.secondary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (isParticipating && imageCount > 0)
            FilledButton.tonalIcon(
              onPressed: onAddPhotos,
              icon: const Icon(Icons.add_a_photo_outlined, size: 18),
              label: const Text('Ajouter'),
            ),
        ],
      ),
    );
  }
}
