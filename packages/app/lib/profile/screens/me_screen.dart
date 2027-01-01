/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/annotations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/profile/widgets/profile_page/profile_page.dart';
import 'package:hollybike/shared/widgets/bloc_provided_builder.dart';

import '../../shared/widgets/hud/hud.dart';
import '../bloc/profile_bloc/profile_bloc.dart';
import '../widgets/profile_modal/profile_modal.dart';

@RoutePage()
class MeScreen extends StatelessWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Hud(
      displayNavBar: true,
      // No appBar — the profile banner manages nav controls
      body: BlocProvidedBuilder<ProfileBloc, ProfileState>(
        builder: (context, bloc, state) {
          final currentProfile = bloc.currentProfile;

          final user = currentProfile is ProfileLoadSuccessEvent
              ? currentProfile.profile
              : null;
          return ProfilePage(
            profileLoading:
                currentProfile == null || currentProfile is ProfileLoadingEvent,
            email: user?.email,
            profile: user?.toMinimalUser(),
            association: user?.association,
            isMe: true,
            onSettings: () => ProfileModal.show(context),
          );
        },
      ),
    );
  }
}
