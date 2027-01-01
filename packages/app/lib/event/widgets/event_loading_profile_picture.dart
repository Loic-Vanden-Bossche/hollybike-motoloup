/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hollybike/shared/widgets/profile_pictures/default_profile_picture.dart';
import 'package:hollybike/shared/widgets/profile_pictures/loading_profile_picture.dart';
import 'package:material_ui/material_ui.dart';

class UserProfilePicture extends StatelessWidget {
  final String? url;
  final String? profilePictureKey;
  final double radius;
  final bool isLoading;

  const UserProfilePicture({
    super.key,
    this.url,
    this.profilePictureKey,
    required this.radius,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final diameter = radius * 2;
    final loading = LoadingProfilePicture(size: diameter);
    if (isLoading) return loading;
    final fallback = DefaultProfilePicture(size: diameter);
    final source = url?.trim();
    if (source == null || source.isEmpty) return fallback;
    return ClipOval(
      child: CachedNetworkImage(
        width: diameter,
        height: diameter,
        fit: BoxFit.cover,
        memCacheWidth: (diameter * MediaQuery.devicePixelRatioOf(context))
            .ceil(),
        cacheKey: profilePictureKey,
        imageUrl: source,
        placeholder: (context, url) => loading,
        errorWidget: (context, url, error) => fallback,
      ),
    );
  }
}
