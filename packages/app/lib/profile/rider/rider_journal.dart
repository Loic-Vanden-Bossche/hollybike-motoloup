import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../offline/library.dart';
import '../../solo/solo_page.dart';
import 'garage.dart';
import 'logbook.dart';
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

  void _map(
    BuildContext context, {
    Recording? record,
    RiderAtlas? routes,
    String? title,
  }) {
    final track = routes ?? atlas;
    if (track == null || track.traces.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RiderMap(
          atlas: track,
          recording: record?.id,
          title: record?.title ?? title ?? 'Toutes mes routes',
        ),
      ),
    );
  }

  Future<void> _record(BuildContext context, Recording record) async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  record.title,
                  style: Theme.of(sheet).textTheme.titleMedium,
                ),
              ),
              if (record.id < 0)
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Ouvrir la balade personnelle'),
                  onTap: () => Navigator.pop(sheet, -3),
                ),
              if (record.id > 0 && record.event != null)
                ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: Text(
                    record.event == fromEvent
                        ? 'Revenir à la sortie'
                        : 'Ouvrir la sortie du club',
                  ),
                  onTap: () => Navigator.pop(sheet, -4),
                ),
              if (atlas?.traces.containsKey(record.id) == true)
                ListTile(
                  leading: const Icon(Icons.map_outlined),
                  title: const Text('Voir le tracé'),
                  onTap: () => Navigator.pop(sheet, -1),
                ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'Moto utilisée',
                  style: Theme.of(sheet).textTheme.titleSmall,
                ),
              ),
              for (final bike in book.bikes)
                ListTile(
                  leading: Icon(
                    record.bike == bike.id
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(bike.title),
                  subtitle: Text('${bike.year} · ${bike.cc} cm³'),
                  onTap: () => Navigator.pop(sheet, bike.id),
                ),
              if (record.bike != null)
                ListTile(
                  leading: const Icon(Icons.link_off_rounded),
                  title: const Text('Retirer l’association'),
                  onTap: () => Navigator.pop(sheet, 0),
                ),
              if (book.bikes.isEmpty)
                ListTile(
                  leading: const Icon(Icons.two_wheeler_rounded),
                  title: const Text('Ajouter une moto au garage'),
                  onTap: () => Navigator.pop(sheet, -2),
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == -4) {
      openEvent(record.event!);
      return;
    }
    if (choice == -3) {
      final ride = context
          .read<OfflineLibrary?>()
          ?.soloRides
          .where((r) => r.id == -record.id && r.owner == book.owner)
          .firstOrNull;
      if (ride != null) await openPersonal(context, ride: ride);
      if (context.mounted) await refresh();
      return;
    }
    if (choice == -2) {
      garage();
      return;
    }
    if (choice == -1) {
      _map(context, record: record);
      return;
    }
    if (choice != record.bike) {
      await save({
        'action': 'assign',
        'journey': record.id,
        'bike': choice == 0 ? null : choice,
      });
    }
  }

  void _places(BuildContext context, String title, List<String> places) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Text(title, style: Theme.of(sheet).textTheme.titleLarge),
              Text(
                title == 'Cols repérés'
                    ? 'Passages estimés à moins de 180 m d’un col répertorié. Des cols peuvent manquer, et un tunnel peut fausser le résultat.'
                    : 'Estimation à partir des tracés enregistrés. Deux points au moins doivent se trouver dans la zone. Les frontières sont simplifiées.',
              ),
              if (places.isEmpty)
                const Text('Aucun lieu identifié pour le moment.'),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [for (final name in places) Chip(label: Text(name))],
              ),
              const Divider(),
              const Text(
                'Contours administratifs 2025 · Etalab et IGN, Licence Ouverte 2.0\nNatural Earth · Pays\nWikidata · Cols, CC0',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overview(BuildContext context, List<Recording> records) {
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
    var track = atlas;
    if (!all && track != null) {
      final ids = records.map((r) => r.id).toSet();
      final paths = Map.of(track.traces)
        ..removeWhere((id, _) => !ids.contains(id));
      track = RiderAtlas(
        traces: paths,
        borders: track.borders,
        uncharted: total - paths.length,
      );
    }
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
                  child: SizedBox(
                    height: 202,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AtlasSketch(key: ValueKey(scope), atlas: track),
                        Positioned(
                          top: 12,
                          left: 12,
                          right: 12,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: c.primaryContainer.withValues(
                                      alpha: .92,
                                    ),
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    child: Text(
                                      caption,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: c.onPrimary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              CircleAvatar(
                                radius: 20,
                                backgroundColor: c.primaryContainer,
                                foregroundColor: c.secondary,
                                child: const Icon(
                                  Icons.open_in_full_rounded,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (track == null)
              Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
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

  Widget _discoveries(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final compact =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(295);
    return Material(
      color: c.primaryContainer,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (icon, label, list) in [
            (Icons.map_outlined, 'Départements', atlas?.departments),
            (Icons.public_rounded, 'Pays', atlas?.countries),
            (Icons.terrain_rounded, 'Cols repérés', atlas?.passes),
          ])
            ListTile(
              enabled: list != null,
              leading: compact ? null : Icon(icon, color: c.secondary),
              title: Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 7,
                children: [
                  Text(
                    list == null ? '…' : '${list.length}',
                    style: TextStyle(
                      color: c.secondary,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  if (!compact)
                    Icon(
                      Icons.chevron_right_rounded,
                      color: c.onPrimaryContainer,
                      size: 19,
                    ),
                ],
              ),
              onTap: list == null ? null : () => _places(context, label, list),
            ),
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
                  _overview(context, records),
                if (focused && records.isNotEmpty)
                  title(
                    journeyId != null
                        ? 'Moto utilisée'
                        : 'Trajets de cette sortie',
                  ),
                if (!focused) ...[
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
                  if (book.records.isNotEmpty) ...[
                    if (scope == JournalScope.all) ...[
                      title('Mes découvertes'),
                      _discoveries(context),
                    ],
                    title('Trajets enregistrés'),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Touchez un trajet pour revoir la sortie, le tracé ou changer de moto.',
                        style: TextStyle(
                          color: c.onPrimaryContainer,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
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
