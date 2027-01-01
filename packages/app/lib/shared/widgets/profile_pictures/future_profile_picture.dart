/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/shared/widgets/profile_pictures/default_profile_picture.dart';
import 'package:hollybike/shared/widgets/profile_pictures/loading_profile_picture.dart';
import 'package:hollybike/shared/widgets/profile_pictures/profile_picture.dart';

class FutureProfilePicture extends StatelessWidget {
  final Future<Profile> profile;
  final double size;

  const FutureProfilePicture({
    super.key,
    required this.profile,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Profile>(
      future: profile,
      builder: (context, snapshot) {
        if (snapshot.hasError) return DefaultProfilePicture(size: size);
        final value = snapshot.data;
        if (value == null) return LoadingProfilePicture(size: size);
        return ProfilePicture(user: value.toMinimalUser(), size: size);
      },
    );
  }
}
