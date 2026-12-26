import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/event/widgets/event_loading_profile_picture.dart';
import 'package:hollybike/image/type/event_image_details.dart';
import 'package:material_ui/material_ui.dart';

import 'image_gallery_details_time.dart';

class ImageGalleryDetailsOwner extends StatelessWidget {
  const ImageGalleryDetailsOwner({super.key, required this.details});

  final EventImageDetails details;

  @override
  Widget build(BuildContext context) {
    final owner = details.owner;
    final theme = Theme.of(context);
    final taken = details.takenDateTime;
    final name = owner.username.trim();
    final username = name.isEmpty ? 'Membre' : name;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: owner.id <= 0
          ? null
          : () => context.router.push(ProfileRoute(urlId: '${owner.id}')),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            UserProfilePicture(
              url: owner.profilePicture,
              profilePictureKey: owner.profilePictureKey,
              radius: 23,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    details.isOwner ? '$username (vous)' : username,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    taken == null
                        ? 'Ajoutée le ${photoTime(details.uploadDateTime)}'
                        : 'Prise le ${photoTime(taken)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
            if (owner.id > 0)
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onPrimaryContainer,
              ),
          ],
        ),
      ),
    );
  }
}
