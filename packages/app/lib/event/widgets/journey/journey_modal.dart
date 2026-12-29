/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/season/season.dart';
import 'package:hollybike/event/trip/grand/grand_trip.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/widgets/journey/journey_modal_header.dart';
import 'package:hollybike/journey/widgets/journey_image.dart';
import 'package:hollybike/journey/widgets/journey_location.dart';
import 'package:hollybike/ui/widgets/modal/glass_bottom_modal.dart';

import '../../types/event_details.dart';
import '../../../journey/roadbook/roadbook_screen.dart';
import '../../../journey/type/minimal_journey.dart';
import 'journey_stats.dart';

class JourneyModal extends StatelessWidget {
  final void Function(int stepId) onViewOnMap;
  final MinimalJourney journey;
  final int stepId;
  final EventDetails? details;

  const JourneyModal({
    super.key,
    required this.journey,
    required this.onViewOnMap,
    required this.stepId,
    this.details,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);

    return GlassBottomModal(
      maxContentHeight: (media.size.height - media.padding.vertical - 64).clamp(
        0,
        560,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Actions header
            JourneyModalHeader(onViewOnMap: onViewOnMap, stepId: stepId),
            const SizedBox(height: 16),

            // Route preview image
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: AspectRatio(
                aspectRatio: JourneyImage.aspectRatio,
                child: JourneyImage(
                  imageKey: journey.previewImageKey,
                  imageUrl: journey.previewImage,
                  lightImageUrl: journey.previewImageLight,
                ),
              ),
            ),
            const SizedBox(height: RideSpacing.inset),

            // Location info
            JourneyLocation(journey: journey, sizeFactor: 1.5),
            const SizedBox(height: RideSpacing.inset),

            JourneyStats(journey: journey),
            if (journey.file != null)
              TextButton.icon(
                onPressed: () => exportSeasonCourse(context, journey.id),
                icon: const Icon(Icons.watch_outlined),
                label: const Text('Exporter le parcours FIT'),
              ),
            if (journey.file case final url?)
              TextButton.icon(
                onPressed: () => openSoloVoyage(
                  context,
                  file: url,
                  activity: details?.activity ?? 'road',
                ),
                icon: const Icon(Icons.route_outlined),
                label: const Text('Préparer les journées'),
              ),
            if (journey.file case final url?)
              PublishedRoadbook(
                key: ValueKey((url, details?.event.updatedAt)),
                url: url,
                details: details,
                stepId: stepId,
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}
