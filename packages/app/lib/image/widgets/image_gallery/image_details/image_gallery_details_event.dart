import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/widgets/event_cover.dart';
import 'package:material_ui/material_ui.dart';

import 'image_gallery_details_time.dart';

class ImageGalleryDetailsEvent extends StatelessWidget {
  const ImageGalleryDetailsEvent({super.key, required this.event});

  final MinimalEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: event.id <= 0
          ? null
          : () => context.router.push(
              EventDetailsRoute(event: event, animate: false),
            ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 58,
              height: 52,
              child: EventCover(
                event: event,
                uniqueKey: 'photo',
                animate: false,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  'Sortie du ${photoTime(event.startDate)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
          if (event.id > 0)
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onPrimaryContainer,
            ),
        ],
      ),
    );
  }
}
