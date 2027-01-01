/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:hollybike/shared/widgets/profile_pictures/default_profile_picture.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/shared/widgets/profile_pictures/profile_picture_container.dart';
import 'package:hollybike/user/types/minimal_user.dart';

class ProfilePicture extends StatelessWidget {
  final MinimalUser user;
  final double size;
  final bool editMode;
  final void Function()? onTap;
  final File? file;

  const ProfilePicture({
    super.key,
    required this.user,
    this.size = 40,
    this.editMode = false,
    this.onTap,
    this.file,
  });

  @override
  Widget build(BuildContext context) {
    final profilePicture = _buildImage(
      (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
    );

    if (editMode) {
      final c = Theme.of(context).colorScheme;
      return Stack(
        children: [
          HeroMode(
            enabled: !editMode,
            child: Hero(
              tag: "user-${user.id}-profile-picture",
              child: ProfilePictureContainer(size: size, child: profilePicture),
            ),
          ),
          ProfilePictureContainer(
            size: size,
            child: ColoredBox(
              color: c.isClub
                  ? c.secondary.withValues(alpha: .88)
                  : Colors.black.withValues(alpha: .6),
            ),
          ),
          ProfilePictureContainer(
            size: size,
            child: Center(
              child: Icon(
                Icons.add_a_photo_outlined,
                color: c.isClub ? c.onSecondary : Colors.white,
                size: size / 3,
              ),
            ),
          ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(size / 2),
                onTap: onTap,
              ),
            ),
          ),
        ],
      );
    }

    return Hero(
      tag: "user-${user.id}-profile-picture",
      child: ProfilePictureContainer(size: size, child: profilePicture),
    );
  }

  Widget _buildImage(int cacheWidth) {
    final fallback = DefaultProfilePicture(size: size);
    if (file != null) {
      return Image.file(
        file!,
        cacheWidth: cacheWidth,
        frameBuilder: fadeImageFrame,
        errorBuilder: (_, _, _) => fallback,
      );
    }

    final source = user.profilePicture?.trim();
    if (source == null || source.isEmpty) return fallback;
    return Image.network(
      source,
      cacheWidth: cacheWidth,
      frameBuilder: fadeImageFrame,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
