/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/journey/roadbook/roadbook_screen.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';

class InitialSearchPlaceholder extends StatelessWidget {
  final void Function() onButtonTap;

  const InitialSearchPlaceholder({super.key, required this.onButtonTap});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 88),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EmptyStatePlaceholder(
              icon: Icons.search_rounded,
              title: 'Sorties et membres',
              subtitle: 'Trouvez une sortie ou un membre par son nom.',
              actionLabel: 'Rechercher',
              actionIcon: Icons.search_rounded,
              onAction: onButtonTap,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => RoadbookScreen.clubMap(context),
              icon: const Icon(Icons.map_outlined),
              label: const Text(
                'Bonnes adresses du club',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
