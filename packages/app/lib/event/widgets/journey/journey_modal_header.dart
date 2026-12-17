/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:material_ui/material_ui.dart';

class JourneyModalHeader extends StatelessWidget {
  final void Function(int stepId) onViewOnMap;
  final int stepId;

  const JourneyModalHeader({
    super.key,
    required this.onViewOnMap,
    required this.stepId,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: FilledButton.tonalIcon(
        onPressed: () async {
          final route = ModalRoute.of(context);
          if (route?.isCurrent != true) return;
          Navigator.of(context).pop();
          await route!.completed;
          onViewOnMap(stepId);
        },
        icon: const Icon(Icons.map_outlined, size: 18),
        label: const Text('Voir sur la carte', textAlign: TextAlign.center),
      ),
    );
  }
}
