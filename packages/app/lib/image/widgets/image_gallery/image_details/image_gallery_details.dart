import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/image/type/event_image.dart';
import 'package:hollybike/image/type/event_image_details.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/journey/widgets/photo_passage.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'image_gallery_details_event.dart';
import 'image_gallery_details_owner.dart';
import 'image_gallery_details_position.dart';
import 'image_gallery_details_time.dart';

class ImageGalleryDetails extends StatelessWidget {
  const ImageGalleryDetails({
    super.key,
    required this.image,
    required this.details,
    required this.visible,
  });

  final EventImage image;
  final EventImageDetails details;
  final bool visible;

  GeolocatedEventImage? get _locatedPhoto {
    final point = details.position;
    if (point == null ||
        !(point.latitude.abs() <= 90 && point.longitude.abs() <= 180)) {
      return null;
    }
    return GeolocatedEventImage(
      id: image.id,
      key: image.key,
      url: image.url,
      width: image.width,
      height: image.height,
      takenDateTime: details.takenDateTime,
      position: point,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photo = _locatedPhoto;
    final event = details.event;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ImageGalleryDetailsOwner(details: details),
        if (photo != null) ...[
          const SizedBox(height: 14),
          ImageGalleryDetailsPosition(photo: photo),
          // Do not request the stage list while the sheet is closed.
          if (visible &&
              RideMap.supported &&
              event.status == EventStatusState.finished)
            PhotoPassage(
              key: ValueKey(image.id),
              eventId: event.id,
              photo: photo,
            ),
        ],
        const SizedBox(height: 12),
        ImageGalleryDetailsEvent(event: event),
        const SizedBox(height: 12),
        Divider(
          height: 1,
          color: theme.colorScheme.outlineVariant.withValues(alpha: .42),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// File properties are already present in the gallery, even when the
/// server cannot return the owner, event or the optional capture date.
class PhotoFileInfo extends StatelessWidget {
  const PhotoFileInfo({super.key, required this.image, required this.details});

  final EventImage image;
  final EventImageDetails? details;

  String get _weight {
    if (image.size < 1024) return '${image.size} o';
    if (image.size < 1024 * 1024) return '${(image.size / 1024).round()} Ko';
    return '${NumberFormat('0.#', 'fr_FR').format(image.size / (1024 * 1024))} Mo';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onPrimaryContainer;
    final properties = [
      if (image.width > 0 && image.height > 0)
        (Icons.aspect_ratio_rounded, '${image.width} × ${image.height} px'),
      if (image.size > 0) (Icons.data_usage_rounded, _weight),
      if (details case final data? when data.takenDateTime != null)
        (
          Icons.cloud_done_outlined,
          'Ajoutée le ${photoTime(data.uploadDateTime)}',
        ),
    ];
    if (properties.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Wrap(
        spacing: 20,
        runSpacing: 8,
        children: [
          for (final (icon, label) in properties)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: muted),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
