/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/shared/widgets/loading_placeholders/gradient_loading_placeholder.dart';
import 'package:hollybike/shared/widgets/profile_pictures/loading_profile_picture.dart';
import 'package:material_ui/material_ui.dart';

import 'profile_banner.dart';

class PlaceholderProfileBanner extends StatelessWidget {
  final int? loadingProfileId;
  final VoidCallback? onBack, onSettings;

  const PlaceholderProfileBanner({
    super.key,
    this.loadingProfileId,
    this.onBack,
    this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    Widget block(double width, double height) => ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: width,
        height: height,
        child: const GradientLoadingPlaceholder(),
      ),
    );
    final name = block(136, 26);
    return ProfileBannerSurface(
      onBack: onBack,
      onSettings: onSettings,
      avatar: LoadingProfilePicture(
        size: 80,
        loadingProfileId: loadingProfileId,
      ),
      children: [
        if (loadingProfileId == null)
          name
        else
          Hero(tag: 'user-$loadingProfileId-username', child: name),
        if (onSettings != null) ...[const SizedBox(height: 6), block(200, 14)],
        const SizedBox(height: 10),
        block(188, 48),
        if (onSettings != null) ...[const SizedBox(height: 10), block(170, 48)],
      ],
    );
  }
}
