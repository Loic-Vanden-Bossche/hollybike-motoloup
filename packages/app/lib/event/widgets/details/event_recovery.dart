import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../trip/trip.dart';
import '../events_list/events_list_placeholder.dart';

/// Stay on this route so retrying, including after consulting a local copy,
/// retains the requested tab, stage or notification action.
class EventRecovery extends StatelessWidget {
  const EventRecovery({
    super.key,
    required this.eventId,
    required this.onRetry,
  });

  final int eventId;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<OfflineLibrary?>();
    final pack = library?.packs[eventId];
    final days = [
      if (pack == null && library != null)
        for (final (id, day) in library.dayPacks.keys)
          if (id == eventId) day,
    ]..sort();
    final journal = library?.recordings.any((r) => r.event == eventId) == true;
    return ScrollablePlaceholder(
      padding: RideSpacing.inset,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: RideSpacing.inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: RideSpacing.gap,
          children: [
            EmptyStatePlaceholder(
              icon: Icons.cloud_off_rounded,
              title: 'Sortie indisponible',
              subtitle:
                  'Vérifiez votre connexion ou votre accès à cette sortie.',
              actionLabel: 'Réessayer',
              actionIcon: Icons.refresh_rounded,
              onAction: onRetry,
            ),
            if (library != null &&
                !library.closed &&
                (pack != null || days.isNotEmpty || journal))
              RideActions(
                children: [
                  if (pack != null)
                    RideAction(
                      icon: Icons.offline_pin_outlined,
                      label: 'Ouvrir la copie téléchargée',
                      detail: Text(
                        '${pack.title} · Enregistrée le ${DateFormat('dd/MM · HH:mm').format(pack.saved)}',
                      ),
                      onTap: () => openOffline(context, library, eventId),
                    ),
                  for (final day in days)
                    RideAction(
                      icon: Icons.offline_pin_outlined,
                      label: 'Ouvrir la copie téléchargée',
                      detail: Text(
                        '${library.dayPacks[(eventId, day)]!.title} · ${tripLabel(day)}',
                      ),
                      onTap: () => openOffline(context, library, eventId, day),
                    ),
                  if (journal && pack == null && days.isEmpty)
                    RideAction(
                      icon: Icons.route_outlined,
                      label: 'Retrouver mon trajet sur ce téléphone',
                      onTap: () => openOffline(context, library, eventId),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
