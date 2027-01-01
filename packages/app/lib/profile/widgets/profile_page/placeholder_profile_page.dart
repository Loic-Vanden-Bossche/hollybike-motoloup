/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/profile/widgets/profile_banner/placeholder_profile_banner.dart';
import 'package:hollybike/shared/widgets/loading_placeholders/gradient_loading_placeholder.dart';
import 'package:material_ui/material_ui.dart';

class PlaceholderProfilePage extends StatelessWidget {
  final int? loadingProfileId;
  final VoidCallback? onBack, onSettings;

  const PlaceholderProfilePage({
    super.key,
    this.loadingProfileId,
    this.onBack,
    this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(20);
    return Semantics(
      label: 'Chargement du profil',
      child: SingleChildScrollView(
        child: Column(
          children: [
            PlaceholderProfileBanner(
              loadingProfileId: loadingProfileId,
              onBack: onBack,
              onSettings: onSettings,
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                spacing: 14,
                children: [
                  if (onSettings != null)
                    ClipRRect(
                      borderRadius: corners,
                      child: const SizedBox(
                        height: 120,
                        child: GradientLoadingPlaceholder(),
                      ),
                    ),
                  Row(
                    spacing: 8,
                    children: [
                      for (var tab = 0; tab < 3; tab++)
                        Expanded(
                          child: ClipRRect(
                            borderRadius: corners,
                            child: const SizedBox(
                              height: 46,
                              child: GradientLoadingPlaceholder(),
                            ),
                          ),
                        ),
                    ],
                  ),
                  ClipRRect(
                    borderRadius: corners,
                    child: const SizedBox(
                      height: 160,
                      child: GradientLoadingPlaceholder(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
