/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/theme/widgets/club_animation.dart';

class EmptyJourneyMap extends StatelessWidget {
  const EmptyJourneyMap({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(56),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const SizedBox(
              height: 150,
              child: ClubAnimation(ClubArtwork.journey),
            ),
            const SizedBox(height: 16),
            Text(
              'Aucun trajet n\'est renseigné pour cette sortie.',
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
