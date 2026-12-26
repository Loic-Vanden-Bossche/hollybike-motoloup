import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../offline/library.dart';
import '../../solo/solo_page.dart';
import 'discovery_sheet.dart';
import 'garage.dart';
import 'logbook.dart';
import 'record_sheet.dart';
import 'rider_atlas.dart';
import 'rider_map.dart';

enum JournalScope { all, club, solo, selection }

class RiderJournal extends StatelessWidget {
  final Logbook book;
  final int? fromEvent;
  final int? journeyId;
  final ValueChanged<int> openEvent;
  final JournalScope scope;
  final ValueChanged<JournalScope> setScope;
  final RiderAtlas? atlas;
  final int loaded;
  final SaveRide save;
  final VoidCallback garage;
  final Future<void> Function() refresh;

  const RiderJournal({
    super.key,
    required this.book,
    required this.fromEvent,
    required this.journeyId,
    required this.openEvent,
    required this.scope,
    required this.setScope,
    required this.atlas,
    required this.loaded,
    required this.save,
    required this.garage,
    required this.refresh,
  });

  Future<void> _map(
    BuildContext context, {
    Recording? record,
    RiderAtlas? routes,
    String? title,
  }) async {
    final track = routes ?? atlas;
    if (track == null || track.traces.isEmpty) return;
    final chosen = await Navigator.of(context).push(
      MaterialPageRoute<Recording>(
        builder: (_) => RiderMap(
          atlas: track,
          book: book,
          recording: record?.id,
          title: title ?? 'Mes routes',
        ),
      ),
    );
    if (!context.mounted || chosen == null) return;
    if (chosen.id < 0) {
      await _personal(context, chosen);
    } else if (chosen.event != null) {
      openEvent(chosen.event!);
    } else {
      await _record(context, chosen);
    }
  }

  Future<void> _personal(BuildContext context, Recording record) async {
    final ride = context
        .read<OfflineLibrary?>()
        ?.soloRides
        .where((r) => r.id == -record.id && r.owner == book.owner)
        .firstOrNull;
    if (ride != null) await openPersonal(context, ride: ride);
    if (context.mounted) await refresh();
  }

  Future<void> _record(BuildContext context, Recording record) async {
    final choice = await showRecordSheet(
      context,
      record: record,
      book: book,
      fromEvent: fromEvent,
      atlas: atlas,
    );
    if (!context.mounted || choice == null) return;
    switch (choice.action) {
      case RecordAction.event:
        if (record.event case final event?) openEvent(event);
      case RecordAction.personal:
        await _personal(context, record);
      case RecordAction.garage:
        garage();
      case RecordAction.map:
        await _map(context, record: record, routes: atlas?.only([record.id]));
      case RecordAction.assign:
        if (choice.bike == record.bike) return;
        final messenger = ScaffoldMessenger.of(context);
        messenger.removeCurrentSnackBar();
        Future<bool> assign(int? bike) =>
            save({'action': 'assign', 'journey': record.id, 'bike': bike});
        if (!await assign(choice.bike) || !context.mounted) return;
        final bike = book.bike(choice.bike);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              bike == null
                  ? 'Association retirée'
                  : 'Trajet associé à ${bike.title}',
            ),
            action: SnackBarAction(
              label: 'Annuler',
              onPressed: () async {
                if (context.mounted) await assign(record.bike);
              },
            ),
          ),
        );
    }
  }

  Future<void> _places(
    BuildContext context,
    RiderAtlas track,
    PlaceKind kind,
  ) async {
    final place = await showDiscoveries(
      context,
      book: book,
      atlas: track,
      kind: kind,
    );
    if (place != null && context.mounted) {
      await _map(
        context,
        routes: track.only(track.visits[place]!),
        title: place.name,
      );
    }
  }

  Widget _overview(
    BuildContext context,
    List<Recording> records,
    RiderAtlas? track,
  ) {
    final c = Theme.of(context).colorScheme;
    final total = records.length;
    final all = scope == JournalScope.all;
    final caption = all
        ? 'Mes routes'
        : switch (scope) {
            JournalScope.solo => 'Mes balades privées',
            JournalScope.selection =>
              journeyId != null ? 'Mon trajet' : 'Cette sortie',
            _ => 'Avec le club',
          };
    return Material(
      color: c.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: c.secondary.withValues(alpha: .28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (total > 0)
            if (track != null && track.traces.isNotEmpty)
              Semantics(
                button: true,
                label: 'Afficher sur la carte · $caption',
                child: GestureDetector(
                  onTap: () => _map(context, routes: track, title: caption),
                  child: _MapCover(
                    track: track,
                    caption: caption,
                    scope: scope,
                  ),
                ),
              )
            else if (track == null)
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: _MapCover.height(context),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        Text(
                          'Préparation des tracés · $loaded / ${book.records.length}',
                        ),
                        LinearProgressIndicator(
                          value: loaded == book.records.length
                              ? null
                              : loaded / book.records.length,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    kilometers(
                      records.fold<int>(0, (m, r) => m + (r.meters ?? 0)),
                    ),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 32,
                      color: c.onPrimary,
                      letterSpacing: -1.1,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  children: [
                    for (final (icon, label) in [
                      (
                        Icons.route_rounded,
                        all
                            ? '${book.outings} balade${book.outings > 1 ? 's' : ''}'
                            : '$total trajet${total > 1 ? 's' : ''}',
                      ),
                      if (all)
                        (
                          Icons.groups_rounded,
                          '${book.companions} compagnon${book.companions > 1 ? 's' : ''}',
                        ),
                    ])
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          Icon(icon, color: c.secondary, size: 20),
                          Flexible(
                            child: Text(
                              label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                if (total == 0)
                  const Text(
                    'Terminez votre premier trajet avec le suivi GPS pour dessiner vos routes.',
                  ),
                if (records.any((r) => r.meters == null))
                  const Text('Les distances manquantes sont exclues du total.'),
                if ((track?.uncharted ?? 0) > 0)
                  TextButton.icon(
                    onPressed: refresh,
                    icon: const Icon(Icons.refresh),
                    label: Text(
                      track!.uncharted == 1
                          ? 'Un tracé indisponible · Réessayer'
                          : '${track.uncharted} tracés indisponibles · Réessayer',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _discoveries(BuildContext context, RiderAtlas? track) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.primaryContainer,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final kind in PlaceKind.values) ...[
            if (kind.index > 0)
              Divider(
                height: 1,
                indent: 64,
                endIndent: 16,
                color: c.outlineVariant.withValues(alpha: .28),
              ),
            InkWell(
              onTap: track == null ? null : () => _places(context, track, kind),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    Icon(kind.icon, color: c.secondary, size: 22),
                    Expanded(
                      child: Text(
                        kind.title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.secondaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          track == null
                              ? '…'
                              : '${track.visits.keys.where((p) => p.kind == kind).length}',
                          style: TextStyle(
                            color: c.secondary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: c.onPrimaryContainer,
                      size: 19,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final bike = book.active;
    final focused = scope == JournalScope.selection;
    final mixed =
        book.records.any((r) => r.id < 0) && book.records.any((r) => r.id > 0);
    final records = switch (scope) {
      JournalScope.selection =>
        book.records
            .where(
              (r) =>
                  r.id > 0 &&
                  (journeyId != null
                      ? r.id == journeyId
                      : r.event == fromEvent),
            )
            .toList(),
      JournalScope.club => book.records.where((r) => r.id > 0).toList(),
      JournalScope.solo => book.records.where((r) => r.id < 0).toList(),
      _ => book.records,
    };
    final track = scope == JournalScope.all
        ? atlas
        : atlas?.only(records.map((r) => r.id));
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 12),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
    return RefreshIndicator(
      color: c.secondary,
      onRefresh: refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverList.list(
              children: [
                if (focused)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.auto_stories_outlined),
                      onPressed: () => setScope(JournalScope.all),
                      label: const Text('Voir tout le carnet'),
                    ),
                  )
                else if (mixed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final (filter, name) in const [
                          (JournalScope.all, 'Tous'),
                          (JournalScope.club, 'Club'),
                          (JournalScope.solo, 'Privés'),
                        ])
                          ChoiceChip(
                            label: Text(name),
                            selected: scope == filter,
                            onSelected: (_) => setScope(filter),
                          ),
                      ],
                    ),
                  ),
                if (focused && records.isEmpty)
                  const Text('Aucun trajet correspondant dans le carnet.')
                else
                  _overview(context, records, track),
                if (focused && records.isNotEmpty)
                  title(
                    journeyId != null
                        ? 'Moto utilisée'
                        : 'Trajets de cette sortie',
                  ),
                if (!focused && scope == JournalScope.all) ...[
                  const SizedBox(height: 12),
                  Material(
                    color: c.secondaryContainer,
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 3,
                      ),
                      leading: Icon(
                        Icons.two_wheeler_rounded,
                        color: c.secondary,
                      ),
                      title: Text(
                        bike?.title ??
                            (book.bikes.isEmpty
                                ? 'Ajouter ma moto'
                                : 'Choisir ma moto'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        bike == null
                            ? 'Mon garage'
                            : 'Moto active · ${kilometers(book.distance(bike.id))}',
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: c.secondary,
                      ),
                      onTap: garage,
                    ),
                  ),
                ],
                if (!focused && records.isNotEmpty) ...[
                  title('Mes découvertes'),
                  ContentReveal(
                    ready: track != null,
                    child: _discoveries(context, track),
                  ),
                  title('Trajets enregistrés'),
                ],
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            sliver: SliverList.builder(
              itemCount: records.length,
              itemBuilder: (_, index) {
                final r = records[index];
                final vehicle = book.bike(r.bike);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Material(
                    color: c.primaryContainer,
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      key: ValueKey('record-${r.id}'),
                      title: Text(
                        r.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              if (r.id < 0) 'Privée',
                              DateFormat('d MMM yyyy', 'fr_FR').format(r.date),
                              if (r.meters != null) kilometers(r.meters!),
                            ].join(' · '),
                          ),
                          Text(
                            vehicle?.title ?? 'Associer une moto',
                            style: TextStyle(
                              color: c.secondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _record(context, r),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MapCover extends StatelessWidget {
  final RiderAtlas track;
  final String caption;
  final JournalScope scope;

  const _MapCover({
    required this.track,
    required this.caption,
    required this.scope,
  });

  // Keep the distance and controls in place while the atlas is prepared.
  static double height(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(13) > 18 ? 272 : 230;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final large = MediaQuery.textScalerOf(context).scale(13) > 18;
    Widget badge(List<Widget> children, {bool action = false}) => Material(
      color: action ? c.secondary : c.primaryContainer.withValues(alpha: .96),
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: children,
        ),
      ),
    );
    return SizedBox(
      height: height(context),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AtlasSketch(key: ValueKey(scope), atlas: track, preview: true),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              spacing: 8,
              children: [
                Flexible(
                  child: badge([
                    Icon(Icons.map_outlined, size: 17, color: c.secondary),
                    Flexible(
                      child: Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: c.onPrimary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ]),
                ),
                badge([
                  if (!large)
                    Text(
                      'Explorer',
                      style: TextStyle(
                        color: c.onSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  Icon(
                    Icons.open_in_full_rounded,
                    size: 17,
                    color: c.onSecondary,
                  ),
                ], action: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
