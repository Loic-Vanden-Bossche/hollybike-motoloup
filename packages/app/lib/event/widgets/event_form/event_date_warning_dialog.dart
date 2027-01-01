/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/theme/widgets/club_animation.dart';

Future<void> showEventDateWarningDialog(BuildContext context, String message) {
  return showGlassConfirmationDialog(
    context: context,
    title: 'Dates/horaires invalides',
    showCancel: false,
    confirmLabel: 'Ok',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox.square(
          dimension: 150,
          child: ClubAnimation(ClubArtwork.calendar),
        ),
        Text(message),
      ],
    ),
  );
}
