/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/shared/widgets/shadow_gradient_stripe.dart';

class ProfileBannerBackground extends StatelessWidget {
  const ProfileBannerBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints.expand(height: 130),
      child: const Stack(
        alignment: Alignment.bottomLeft,
        children: [
          ClubIllustration(
            child: Image(
              image: AssetImage("assets/images/wallpaper.jpg"),
              repeat: ImageRepeat.repeatX,
              width: double.infinity,
            ),
          ),
          ShadowGradientStripe(),
        ],
      ),
    );
  }
}
