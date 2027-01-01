import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/user_journey/type/journey_order.dart';
import 'package:hollybike/user_journey/widgets/journey_sort.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'logbook.dart';
import 'rider_atlas.dart';
import 'route_picker.dart';

enum JournalScope { all, club, solo, selection }

const _activities = {'moto': 'Moto', 'cycle': 'Tous les vélos', ...cycleLabels};

String journalMonth(DateTime date) => capitalize(_month.format(date));
final _month = DateFormat('MMMM yyyy', 'fr_FR');

/// Owned by the entry screen, so a change of tab, map or data source never
/// recreates the search field or changes the chosen period.
class JournalFilter {
  JournalFilter(this.scope);
  JournalScope scope;
  final input = TextEditingController();
  bool searching = false;
  JourneyOrder order = JourneyOrder.newest;
  int? bike;
  String? activity;
  DateTime? month;
  bool get filtered =>
      activity != null ||
      bike != null ||
      month != null ||
      input.text.trim().isNotEmpty;

  void reset() {
    input.clear();
    searching = false;
    bike = null;
    activity = null;
    month = null;
    order = JourneyOrder.newest;
  }

  List<Recording> select(
    Logbook book,
    RiderAtlas? atlas, {
    int? event,
    int? journey,
  }) {
    final words = foldSearch(input.text).split(' ')
      ..removeWhere((w) => w.isEmpty);
    final places = <int, List<AtlasPlace>>{};
    if (words.isNotEmpty && atlas != null) {
      for (final entry in atlas.visits.entries) {
        for (final id in entry.value) {
          (places[id] ??= []).add(entry.key);
        }
      }
    }
    final result = book.records.where((r) {
      if (scope == JournalScope.selection) {
        return journey != null
            ? r.id == journey
            : event != null && r.id > 0 && r.event == event;
      }
      if (scope == JournalScope.club && r.id < 0 ||
          scope == JournalScope.solo && r.id > 0 ||
          (activity != null &&
              (activity == 'cycle'
                  ? r.cycle == null
                  : r.activity != activity)) ||
          bike != null && bike != r.bike ||
          month != null && !DateUtils.isSameMonth(month, r.date)) {
        return false;
      }
      if (words.isEmpty) return true;
      final ride = AtlasRide(
        r,
        r.cycle?.summary ?? book.bike(r.bike)?.title,
        places[r.id] ?? const [],
      );
      return words.every(ride.keywords.contains);
    }).toList();
    if (order == JourneyOrder.newest) return result;
    num? value(Recording r) => switch (order) {
      JourneyOrder.distance => r.meters,
      JourneyOrder.duration => r.seconds,
      JourneyOrder.climb => r.ascent,
      _ => null,
    };
    result.sort((a, b) {
      final time = b.date.compareTo(a.date);
      if (order == JourneyOrder.oldest && time != 0) return -time;
      final delta = (value(b) ?? -1).compareTo(value(a) ?? -1);
      if (delta != 0) return delta;
      return time != 0 ? time : b.id.compareTo(a.id);
    });
    return result;
  }
}

class JournalControls extends StatelessWidget {
  const JournalControls({
    super.key,
    required this.filter,
    required this.book,
    required this.changed,
  });
  final JournalFilter filter;
  final Logbook book;
  final VoidCallback changed;

  Future<void> _options(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final months = <DateTime>{
      for (final record in book.records)
        DateTime(record.date.year, record.date.month),
      ?filter.month,
    };
    var order = filter.order;
    var bike = filter.bike;
    var activity = filter.activity;
    var month = filter.month;
    final hasCycles = book.records.any((r) => r.cycle != null);
    final confirm = await showRideSheet<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => RideSheetForm(
          title: 'Trier et filtrer',
          icon: Icons.tune_rounded,
          subtitle: switch (filter.scope) {
            JournalScope.club => 'Trajets du club',
            JournalScope.solo => 'Balades privées',
            _ => 'Tous les trajets',
          },
          footer: FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Appliquer'),
          ),
          children: [
            RideChoiceField<JourneyOrder>(
              label: 'Ordre des trajets',
              icon: order.icon,
              options: {for (final o in JourneyOrder.values) o: o.description},
              value: order,
              onChanged: (value) => update(() => order = value),
            ),
            RideChoiceField<DateTime?>(
              label: 'Mois',
              icon: Icons.calendar_month_rounded,
              value: month,
              options: {
                null: 'Tous les mois',
                for (final m in months) m: journalMonth(m),
              },
              onChanged: (value) => update(() => month = value),
            ),
            if (hasCycles || activity != null)
              RideChoiceField<String?>(
                label: 'Pratique',
                icon: Icons.route_rounded,
                value: activity,
                options: const {null: 'Toutes les pratiques', ..._activities},
                onChanged: (value) => update(() {
                  activity = value;
                  if (activity != 'moto') bike = null;
                }),
              ),
            if ((activity == null || activity == 'moto') &&
                (book.bikes.isNotEmpty || bike != null))
              RideChoiceField<int?>(
                label: 'Moto',
                icon: Icons.two_wheeler_rounded,
                value: bike,
                options: {
                  null: 'Toutes les motos',
                  for (final choice in book.bikes)
                    choice.id: choice.archived
                        ? '${choice.title} · Archivée'
                        : choice.title,
                  if (bike != null && book.bike(bike) == null)
                    bike: 'Moto indisponible',
                },
                onChanged: (value) => update(() {
                  bike = value;
                  if (value != null && hasCycles) activity = 'moto';
                }),
              ),
            if (order != JourneyOrder.newest ||
                activity != null ||
                bike != null ||
                month != null)
              TextButton.icon(
                onPressed: () => update(() {
                  order = JourneyOrder.newest;
                  activity = null;
                  bike = null;
                  month = null;
                }),
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text('Réinitialiser'),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted || confirm != true) return;
    filter
      ..order = order
      ..activity = activity
      ..bike = bike
      ..month = month;
    changed();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (scope, label) in const [
                (JournalScope.all, 'Tous'),
                (JournalScope.club, 'Club'),
                (JournalScope.solo, 'Privés'),
              ])
                ChoiceChip(
                  label: Text(label),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  selected: filter.scope == scope,
                  showCheckmark: false,
                  selectedColor: c.secondaryContainer,
                  onSelected: (_) {
                    filter.scope = scope;
                    changed();
                  },
                ),
              IconButton(
                tooltip: filter.searching
                    ? 'Fermer la recherche'
                    : 'Rechercher un trajet',
                icon: Icon(
                  filter.searching
                      ? Icons.search_off_rounded
                      : Icons.search_rounded,
                ),
                onPressed: () {
                  filter.searching = !filter.searching;
                  if (!filter.searching) filter.input.clear();
                  changed();
                },
              ),
              IconButton(
                tooltip: 'Trier et filtrer',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => _options(context),
              ),
            ],
          ),
          if (filter.searching)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: RideSheetSearch(
                controller: filter.input,
                autofocus: true,
                label: 'Rechercher un trajet',
                hint: 'Destination, moto, période…',
                onChanged: (_) => changed(),
              ),
            ),
          if (filter.activity != null ||
              filter.order != JourneyOrder.newest ||
              filter.bike != null ||
              filter.month != null)
            Wrap(
              spacing: 6,
              children: [
                if (filter.activity != null)
                  InputChip(
                    label: Text(_activities[filter.activity]!),
                    onDeleted: () {
                      filter.activity = null;
                      filter.bike = null;
                      changed();
                    },
                  ),
                if (filter.order != JourneyOrder.newest)
                  InputChip(
                    label: Text(filter.order.label),
                    onDeleted: () {
                      filter.order = JourneyOrder.newest;
                      changed();
                    },
                  ),
                if (filter.bike != null)
                  InputChip(
                    label: Text(
                      book.bike(filter.bike)?.title ?? 'Moto sélectionnée',
                      overflow: TextOverflow.ellipsis,
                    ),
                    onDeleted: () {
                      filter.bike = null;
                      changed();
                    },
                  ),
                if (filter.month case final date?)
                  InputChip(
                    label: Text(journalMonth(date)),
                    onDeleted: () {
                      filter.month = null;
                      changed();
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
