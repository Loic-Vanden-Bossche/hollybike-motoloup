/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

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
            child: Container(color: Colors.black.withValues(alpha: 0.6)),
          ),
          ProfilePictureContainer(
            size: size,
            child: Center(
              child: Icon(
                Icons.add_a_photo_outlined,
                color: Colors.white,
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
    if (file != null) {
      return Image.file(
        file!,
        cacheWidth: cacheWidth,
        frameBuilder: fadeImageFrame,
      );
    }

    if (user.profilePicture == null) {
      return Image.asset("assets/images/placeholder_profile_picture.jpg");
    }

    return Image.network(
      user.profilePicture!,
      cacheWidth: cacheWidth,
      frameBuilder: fadeImageFrame,
    );
  }
}
