/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';

import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';

class EmptySearchPlaceholder extends StatelessWidget {
  final String? lastSearch;

  const EmptySearchPlaceholder({super.key, required this.lastSearch});

  @override
  Widget build(BuildContext context) {
    final query = lastSearch?.trim() ?? '';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: EmptyStatePlaceholder(
          icon: Icons.search_off_rounded,
          title: query.isEmpty
              ? 'Aucun résultat'
              : 'Aucun résultat pour « $query »',
          subtitle: 'Essayez un nom de sortie, de membre ou un outil comme « garage ».',
        ),
      ),
    );
  }
}
