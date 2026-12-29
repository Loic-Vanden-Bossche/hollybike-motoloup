import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart'
    show rideDistance;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'atlas_sketch.dart';
import 'logbook.dart';
import 'rider_atlas.dart';

enum RecordAction { event, personal, map, garage, assign, correct }

typedef RecordChoice = ({RecordAction action, int? bike});

Future<RecordChoice?> showRecordSheet(
  BuildContext context, {
  required Recording record,
  required Logbook book,
  required int? fromEvent,
  required RiderAtlas? atlas,
}) => showRideSheet<RecordChoice>(
  context: context,
  builder: (sheet) {
    final theme = Theme.of(sheet);
    final c = theme.colorScheme;
    final personal = record.id < 0;
    final bikes = book.bikes.where(
      (bike) => !bike.archived || bike.id == record.bike,
    );
    final date = DateFormat('d MMM yyyy · HH:mm', 'fr_FR').format(record.date);
    final distance = record.meters == null
        ? null
        : rideDistance(record.meters!);
    final hasMap =
        atlas?.traces[record.id]?.any((line) => line.length > 1) == true;
    final compact =
        MediaQuery.sizeOf(sheet).width <
        MediaQuery.textScalerOf(sheet).scale(315);
    final distanceOnMap = hasMap && !compact && distance != null;

    void choose(RecordAction action, [int? bike]) =>
        Navigator.pop<RecordChoice>(sheet, (action: action, bike: bike));

    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      children: [
        RideSheetHeader(
          title: record.title,
          icon: personal ? Icons.lock_outline_rounded : Icons.route_rounded,
          subtitle: [
            date,
            if (!distanceOnMap && distance != null) distance,
          ].join(' · '),
        ),
        if (hasMap && atlas != null)
          _RecordMap(
            atlas: atlas,
            id: record.id,
            distance: distanceOnMap ? distance : null,
            onOpen: () => choose(RecordAction.map),
          ),
        if (personal || record.event != null)
          Padding(
            padding: EdgeInsets.only(top: hasMap ? 12 : 0),
            child: OutlinedButton.icon(
              onPressed: () =>
                  choose(personal ? RecordAction.personal : RecordAction.event),
              icon: Icon(
                personal ? Icons.lock_outline_rounded : Icons.event_outlined,
              ),
              label: Text(
                personal
                    ? 'Ouvrir la balade personnelle'
                    : record.event == fromEvent
                    ? 'Revenir à la sortie'
                    : 'Ouvrir la sortie du club',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (record.cycle != null) Text(record.cycle!.summary),
        OutlinedButton.icon(
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Corriger l’activité'),
          onPressed: () => choose(RecordAction.correct),
        ),
        if (record.cycle == null) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text('Moto utilisée', style: theme.textTheme.titleMedium),
              if (bikes.isNotEmpty)
                TextButton.icon(
                  onPressed: () => choose(RecordAction.garage),
                  label: const Text('Garage'),
                  icon: const Icon(Icons.north_east_rounded, size: 16),
                  iconAlignment: IconAlignment.end,
                ),
            ],
          ),
          if (bikes.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FilledButton.icon(
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'Ajouter une moto au garage',
                  textAlign: TextAlign.center,
                ),
                onPressed: () => choose(RecordAction.garage),
              ),
            )
          else ...[
            if (record.bike == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Choisissez la moto de ce trajet.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: c.onPrimaryContainer,
                  ),
                ),
              ),
            for (final bike in bikes)
              RideSheetOption(
                leading: _BikePhoto(bike),
                title: bike.title,
                subtitle: [
                  if (bike.details.isNotEmpty) bike.details,
                  if (bike.active) 'Moto active',
                  if (bike.archived) 'Moto archivée',
                ].join(' · '),
                selected: record.bike == bike.id,
                trailing: record.bike == bike.id
                    ? Icon(Icons.check_circle_rounded, color: c.secondary)
                    : Icon(
                        Icons.radio_button_unchecked_rounded,
                        color: c.onPrimaryContainer,
                      ),
                onTap: record.bike == bike.id
                    ? null
                    : () => choose(RecordAction.assign, bike.id),
              ),
          ],
          if (record.bike != null)
            TextButton.icon(
              icon: const Icon(Icons.link_off_rounded),
              label: const Text('Retirer l’association'),
              onPressed: () => choose(RecordAction.assign),
            ),
        ],
      ],
    );
  },
);

/// Reuse the journal's paper rendering and its reserved top gutter. Only
/// this recording is drawn, with no request for street tiles or a new outline.
class _RecordMap extends StatelessWidget {
  const _RecordMap({
    required this.atlas,
    required this.id,
    required this.distance,
    required this.onOpen,
  });

  final RiderAtlas atlas;
  final int id;
  final String? distance;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final large = MediaQuery.textScalerOf(context).scale(14) > 18;
    Widget badge(Color color, Widget child) => DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: child,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          Positioned.fill(
            child: AtlasSketch(atlas: atlas, recording: id, preview: true),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: EdgeInsets.fromLTRB(10, 10, 10, large ? 126 : 108),
                child: Row(
                  spacing: 8,
                  children: [
                    if (distance != null)
                      badge(
                        c.primaryContainer,
                        Text(distance!, style: theme.textTheme.titleSmall),
                      ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: badge(
                          c.secondary,
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              Flexible(
                                child: Text(
                                  'Voir le tracé',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: c.onSecondary,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.open_in_full_rounded,
                                color: c.onSecondary,
                                size: 16,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BikePhoto extends StatelessWidget {
  const _BikePhoto(this.bike);
  final Bike bike;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final icon = Icon(Icons.two_wheeler_rounded, color: c.secondary);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: c.secondaryContainer,
        child: SizedBox.square(
          dimension: 44,
          child: bike.photo == null
              ? icon
              : Image.memory(
                  bike.photo!,
                  fit: BoxFit.cover,
                  cacheWidth: 144,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => icon,
                ),
        ),
      ),
    );
  }
}
