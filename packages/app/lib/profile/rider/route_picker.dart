import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'logbook.dart';
import 'rider_atlas.dart';

class AtlasRide {
  final Recording record;
  final String? bike;
  final List<AtlasPlace> places;
  AtlasRide(this.record, this.bike, this.places);

  static List<AtlasRide> from(Logbook book, RiderAtlas atlas) {
    final byId = <int, List<AtlasPlace>>{};
    for (final entry in atlas.visits.entries) {
      for (final id in entry.value) {
        (byId[id] ??= []).add(entry.key);
      }
    }
    return [
      for (final r in book.records)
        if (atlas.traces.containsKey(r.id))
          AtlasRide(r, book.bike(r.bike)?.title, byId[r.id] ?? const []),
    ];
  }

  late final date = DateFormat('d MMM yyyy', 'fr_FR').format(record.date);
  late final summary = [
    date,
    if (record.meters case final m?) kilometers(m),
    if (record.id < 0) 'Privée',
  ].join(' · ');
  late final keywords = foldSearch(
    [
      record.title,
      ?record.eventName,
      ?record.step,
      ?record.destination,
      ?bike,
      record.id < 0 ? 'privée solo' : 'club',
      date,
      DateFormat('MMMM', 'fr_FR').format(record.date),
      DateFormat('dd/MM/yyyy', 'fr_FR').format(record.date),
      for (final p in places) p.name,
    ].join(' '),
  );
}

class RoutePicker extends StatefulWidget {
  final List<AtlasRide> routes;
  final int? selected;
  const RoutePicker({super.key, required this.routes, required this.selected});
  @override
  State<RoutePicker> createState() => _RoutePickerState();
}

class _RoutePickerState extends State<RoutePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final terms = _query.split(' ');
    final indices = [
      for (final (i, trip) in widget.routes.indexed)
        if (_query.isEmpty || terms.every(trip.keywords.contains)) i,
    ];
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        const SliverToBoxAdapter(
          child: RideSheetHeader(
            title: 'Choisir un trajet',
            icon: Icons.route_rounded,
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: RideSheetSearch(
              label: 'Rechercher un trajet',
              hint: 'Lieu, moto, année…',
              onChanged: (v) => setState(() => _query = foldSearch(v)),
            ),
          ),
        ),
        if (indices.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Aucun trajet trouvé. Essayez un autre lieu, une moto ou une année.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        SliverList.builder(
          itemCount: indices.length,
          itemBuilder: (_, row) {
            final i = indices[row];
            final trip = widget.routes[i];
            final location = trip.places
                .where((p) => p.kind == PlaceKind.pass)
                .firstOrNull;
            return RideSheetOption(
              key: ValueKey('route-option-${trip.record.id}'),
              selected: i == widget.selected,
              icon: trip.record.id < 0
                  ? Icons.lock_outline_rounded
                  : Icons.route_rounded,
              title: trip.record.title,
              subtitle: [trip.summary, ?trip.bike, ?location?.name].join(' · '),
              onTap: () => Navigator.pop(context, i),
            );
          },
        ),
      ],
    );
  }
}
