import 'package:hollybike/shared/utils/strings.dart';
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
      ?bike,
      record.id < 0 ? 'privée solo' : 'club',
      date,
      DateFormat('MMMM', 'fr_FR').format(record.date),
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
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final terms = foldSearch(_query).split(' ');
    final indices = [
      for (final (i, trip) in widget.routes.indexed)
        if (_query.isEmpty || terms.every(trip.keywords.contains)) i,
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: .92,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: TextField(
                    controller: _field,
                    textInputAction: TextInputAction.search,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      labelText: 'Rechercher un trajet',
                      hintText: 'Lieu, moto, année…',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Effacer',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _field.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                  ),
                ),
              ),
              if (indices.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aucun trajet trouvé. Essayez un autre lieu, une moto ou une année.',
                    ),
                  ),
                ),
              SliverList.builder(
                itemCount: indices.length,
                itemBuilder: (_, row) {
                  final i = indices[row];
                  final trip = widget.routes[i];
                  final active = i == widget.selected;
                  final location = trip.places
                      .where((p) => p.kind == PlaceKind.pass)
                      .firstOrNull;
                  return ListTile(
                    key: ValueKey('route-option-${trip.record.id}'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 6,
                    ),
                    leading: Icon(
                      active
                          ? Icons.check_circle_rounded
                          : trip.record.id < 0
                          ? Icons.lock_outline_rounded
                          : Icons.route_rounded,
                      color: theme.colorScheme.secondary,
                    ),
                    selected: active,
                    selectedColor: theme.colorScheme.secondary,
                    selectedTileColor: theme.colorScheme.secondaryContainer,
                    title: Text(
                      trip.record.title,
                      style: theme.textTheme.titleSmall,
                    ),
                    subtitle: Text(
                      [
                        trip.summary,
                        if (trip.bike != null) trip.bike!,
                        if (location != null) location.name,
                      ].join(' · '),
                    ),
                    onTap: () => Navigator.pop(context, i),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
