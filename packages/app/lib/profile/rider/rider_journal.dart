import 'package:hollybike/event/trip/grand/grand_trip.dart';
import 'package:hollybike/season/season.dart';
import 'package:hollybike/theme/club_finish.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/club_header_painter.dart';
import 'package:flutter/rendering.dart' show RenderSliverList;
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/journey/preview/preview_cache.dart';
import 'package:hollybike/journey/loops/collections.dart';
import 'package:hollybike/journey/loops/models.dart' show LoopPlace;
import 'package:hollybike/journey/loops/workshop.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/user_journey/type/journey_order.dart';
import 'package:hollybike/user_journey/widgets/journey_thumbnail.dart';
import 'package:hollybike/user_journey/widgets/ride_history_section.dart';
import 'package:hollybike/user_journey/widgets/ride_history_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/cycling/cycle_picker.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';

import '../../offline/library.dart';
import '../../solo/personal_sync_status.dart';
import '../../solo/solo_page.dart';
import '../../solo/solo_history.dart';
import '../../solo/solo_plan.dart';
import '../../solo/solo_ride.dart';
import '../widgets/journey_outlines.dart';
import 'journal_filter.dart';
import 'discovery_sheet.dart';
import 'garage.dart';
import 'logbook.dart';
import 'record_sheet.dart';
import 'rider_atlas.dart';
import 'rider_map.dart';
import 'rider_progress.dart';

class RiderJournal extends StatelessWidget {
  final Logbook book;
  final int? fromEvent;
  final int? journeyId;
  final ValueChanged<int> openEvent;
  final JournalFilter filter;
  final Widget? notice;
  JournalScope get scope => filter.scope;
  final VoidCallback changed;
  final bool localOnly, embedded, nested;
  final OfflineLibrary? library;
  final Future<void> Function(SoloRide)? onOpen;
  final Future<void> Function(Recording, {bool map})? details;
  final JourneyOutlines? outlines;
  final String? cacheScope;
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
    required this.filter,
    this.notice,
    required this.changed,
    required this.localOnly,
    required this.embedded,
    required this.nested,
    required this.library,
    required this.onOpen,
    required this.details,
    required this.outlines,
    required this.cacheScope,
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
    AtlasPlace? place,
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
          onExplore: library?.session == null
              ? null
              : (record) => _explore(context, record, place: place),
          onCollect: library?.session == null
              ? null
              : (record) => _collect(context, record, place: place),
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

  LoopPlace? _start(Recording? record, AtlasPlace? place) {
    final point = place?.point;
    if (place != null && point != null) {
      return LoopPlace(place.name, [
        point.$1,
        point.$2,
      ], place.kind == PlaceKind.pass ? 'pass' : 'other');
    }
    if (record == null) return null;
    final line = atlas?.traces[record.id]?.firstOrNull;
    if (line == null || line.isEmpty) return null;
    final p = line.first;
    return LoopPlace('Départ · ${record.label}', [p.$1, p.$2]);
  }

  Future<void> _explore(
    BuildContext context,
    Recording? record, {
    AtlasPlace? place,
    List<LoopPlace> via = const [],
  }) => openPersonal(
    context,
    initialMode: SoloMode.loop,
    workshop: LoopSeed(
      start: _start(record, place),
      via: via,
      cycle: record?.cycle,
      explore: true,
    ),
  );

  Future<void> _collect(
    BuildContext context,
    Recording? record, {
    AtlasPlace? place,
  }) async {
    final lib = library;
    if (lib == null || lib.closed) return;
    final chosen = await chooseCollection(
      context,
      lib,
      add: place?.point == null ? null : _start(record, place),
    );
    if (chosen == null || !context.mounted || lib.closed) return;
    await _explore(context, record, via: chosen);
  }

  Future<void> _personal(BuildContext context, Recording record) async {
    final ride = library?.soloRides
        .where((r) => r.id == -record.id && r.owner == book.owner)
        .firstOrNull;
    if (ride == null || library?.closed == true) return;
    if (onOpen != null) {
      await onOpen!(ride);
    } else {
      await openPersonal(context, ride: ride);
    }
    if (context.mounted) await refresh();
  }

  Future<void> _correct(BuildContext context, Recording r) async {
    final session =
        library?.session ?? context.read<AuthBloc?>()?.state.authSession?.key;
    if (session == null || library?.closed == true) return;
    final choice = await showRideSheet<int>(
      context: context,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        children: [
          const RideSheetHeader(
            title: 'Corriger l’activité',
            subtitle: 'Choisissez la pratique et la monture du trajet.',
          ),
          RideSheetOption(
            title: 'Vélo',
            icon: Icons.directions_bike_outlined,
            onTap: () => Navigator.pop(sheet, -1),
          ),
          for (final bike in book.available)
            RideSheetOption(
              title: 'Moto · ${bike.title}',
              icon: Icons.two_wheeler_rounded,
              onTap: () => Navigator.pop(sheet, bike.id),
            ),
          RideSheetOption(
            title: 'Moto sans affectation',
            icon: Icons.two_wheeler_rounded,
            onTap: () => Navigator.pop(sheet, 0),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    final cycle = choice == -1
        ? await chooseCycle(context, session, current: r.cycle)
        : null;
    if (!context.mounted || cycle == null && choice < 0) return;
    final before =
        r.cycle?.summary ?? book.bike(r.bike)?.title ?? 'Moto sans affectation';
    final after =
        cycle?.summary ?? book.bike(choice)?.title ?? 'Moto sans affectation';
    final distance = r.meters == null
        ? 'Distance inconnue'
        : kilometers(r.meters!);
    if (await showGlassConfirmationDialog(
              context: context,
              title: 'Transférer ce trajet ?',
              message:
                  '$distance\nDe $before\nVers $after\nLe kilométrage d’entretien est recalculé. Les points GPS et photos restent inchangés.',
              confirmLabel: 'Confirmer',
            ) !=
            true ||
        !context.mounted ||
        library?.closed == true) {
      return;
    }
    final snapshot = cycle?.withIntervals(r.cycle?.walking ?? []);
    await save({
      'action': 'correct',
      'journey': r.id,
      'activity': snapshot?.activity ?? 'moto',
      'bike': choice > 0 ? choice : 0,
      'cycle': ?snapshot?.toJson(),
    });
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
      case RecordAction.correct:
        await _correct(context, record);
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

  Future<void> openPlaces(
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
        place: place,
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
    final all = scope == JournalScope.all && !filter.filtered;
    final outings = records.map((r) => r.outing).toSet().length;
    final seconds = records.fold<int>(
      0,
      (value, r) => value + (r.seconds ?? 0),
    );
    final caption = all
        ? 'Mes routes'
        : switch (scope) {
            JournalScope.solo => 'Mes balades privées',
            JournalScope.selection =>
              journeyId != null ? 'Mon trajet' : 'Cette sortie',
            JournalScope.club => 'Avec le club',
            JournalScope.all => 'Ma sélection',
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
          if (!embedded && total > 0)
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
          _OverviewPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                if (scope == JournalScope.solo || localOnly)
                  Row(
                    spacing: 6,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        color: c.onSecondaryContainer,
                        size: 17,
                      ),
                      Expanded(
                        child: Text(
                          scope == JournalScope.solo
                              ? 'Carnet privé · Vous uniquement'
                              : 'Bilan provisoire · Balades privées uniquement',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: c.onSecondaryContainer),
                        ),
                      ),
                    ],
                  ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    records.every((r) => r.meters == null)
                        ? 'Distance indisponible'
                        : rideDistance(
                            records.fold<int>(0, (m, r) => m + (r.meters ?? 0)),
                          ),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 32,
                      color: c.isClub ? c.secondary : c.onPrimary,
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
                        all || scope == JournalScope.solo
                            ? '$outings balade${outings > 1 ? 's' : ''}'
                            : '$total trajet${total > 1 ? 's' : ''}',
                      ),
                      if (records.isNotEmpty &&
                          records.every((r) => r.seconds != null))
                        (Icons.schedule_rounded, rideTime(seconds)),
                      if (all && !localOnly)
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
              onTap: track == null
                  ? null
                  : () => openPlaces(context, track, kind),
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

  Widget _tile(BuildContext context, Recording r, SoloRide? ride) {
    final private = r.id < 0;
    final bike = book.bike(r.bike);
    final photos = ride?.photos.length ?? 0;
    final lines = atlas?.traces[r.id];
    final label = r.label;
    final subtitle = [
      if (private)
        switch (ride?.mode) {
          SoloMode.loop => 'Boucle privée',
          SoloMode.destination => 'Destination privée',
          SoloMode.gpx => 'GPX privé',
          _ => 'Balade privée',
        }
      else if (r.eventName != null && label != r.eventName)
        r.eventName!
      else
        'Club',
      if (bike != null) bike.title,
      if (r.cycle != null) '${r.cycle!.label} · ${r.cycle!.name}',
    ].join(' · ');
    final debrief = embedded && !private && details != null;
    return RideHistoryTile(
      key: ValueKey('record-${r.id}'),
      date: r.date,
      title: label,
      subtitle: subtitle,
      chronological: filter.order.chronological,
      durationFirst: filter.order == JourneyOrder.duration,
      meters: r.meters,
      seconds: r.seconds,
      preview: ride != null
          ? SoloRidePreview(ride)
          : !private && (lines != null || outlines != null)
          ? JourneyThumbnail(
              outlines: outlines,
              id: r.id,
              title: label,
              cacheIdentity: cacheScope == null
                  ? null
                  : PreviewCache.identity([
                      'history',
                      cacheScope,
                      book.owner,
                      r.id,
                      r.date.millisecondsSinceEpoch,
                      r.meters,
                      r.seconds,
                      r.ascent,
                      r.summit,
                    ]),
              lines: lines == null
                  ? null
                  : () => [
                      for (final line in lines)
                        [
                          for (final p in line) [p.$1, p.$2],
                        ],
                    ],
              onTap: () => embedded
                  ? details?.call(r, map: true)
                  : _map(context, record: r, routes: atlas?.only([r.id])),
            )
          : null,
      details: [
        if (r.ascent case final gain? when gain >= 0)
          RideStat.ascent(gain, accent: filter.order == JourneyOrder.climb),
        if (r.summit case final peak?)
          RideStat(
            icon: Icons.terrain_outlined,
            text: 'Max. ${rideNumber(peak, decimals: 0)} m',
            tooltip: 'Altitude maximale',
          ),
        if (photos > 0)
          RideStat(
            icon: Icons.photo_library_outlined,
            text: photos == 1 ? '1 photo' : '$photos photos',
            tooltip: 'Photos sur ce téléphone',
          ),
      ],
      onTap: () {
        if (private && (embedded || localOnly)) {
          _personal(context, r);
        } else if (debrief) {
          details!(r);
        } else {
          _record(context, r);
        }
      },
      actionTooltip: debrief
          ? (r.cycle == null
                ? 'Bilan moto et comparaison'
                : 'Bilan vélo et comparaison')
          : null,
      actionLabel: debrief ? 'Bilan' : 'Détails',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final bike = book.active;
    final focused = scope == JournalScope.selection;
    final records = filter.select(
      book,
      atlas,
      event: fromEvent,
      journey: journeyId,
    );
    final track = scope == JournalScope.all && !filter.filtered
        ? atlas
        : atlas?.only(records.map((r) => r.id));
    final rides = {
      if (library != null && !library!.closed)
        for (final ride in library!.soloRides)
          if (ride.owner == book.owner) -ride.id: ride,
    };
    final current = rides.values.where((r) => !r.saved).firstOrNull;
    final medals = focused && !localOnly && records.isNotEmpty
        ? RiderProgress.earnedOn(book, atlas, records.map((r) => r.id))
        : const <RiderMedal>[];
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 12),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
    return RefreshIndicator(
      color: c.secondary,
      onRefresh: refresh,
      child: PreviewGallery(
        child: _JournalView(
          records: records,
          nested: nested,
          partial: localOnly,
          scope: scope,
          revision: (
            filter.order,
            filter.input.text,
            filter.bike,
            filter.month,
          ),
          header: [
            ?notice,
            if (library?.session != null && !focused)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: const Text('Ma saison'),
                      onPressed: () async {
                        await openSeason(context);
                        if (context.mounted) await refresh();
                      },
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.file_upload_outlined),
                      label: const Text('Importer une activité'),
                      onPressed: () => openSeason(context, tab: 'Activités'),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.terrain_outlined),
                      label: const Text('Mes ascensions'),
                      onPressed: () =>
                          openSeason(context, tab: 'Mes ascensions'),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.route_outlined),
                      label: const Text('Préparer les journées'),
                      onPressed: () =>
                          openSoloVoyage(context, book: book, atlas: atlas),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.emoji_events_outlined),
                      label: const Text('Défis et badges'),
                      onPressed: () => openSeasonClub(context, tab: 'Défis'),
                    ),
                  ],
                ),
              ),
            if (focused)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.auto_stories_outlined),
                  onPressed: () {
                    filter.scope = JournalScope.all;
                    changed();
                  },
                  label: const Text('Voir tout le carnet'),
                ),
              )
            else
              JournalControls(filter: filter, book: book, changed: changed),
            if (library != null &&
                (scope == JournalScope.solo || scope == JournalScope.all))
              PersonalSyncStatus(
                library: library!,
                importOnly: scope != JournalScope.solo,
              ),
            if (current != null && scope == JournalScope.solo && onOpen != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: CurrentSoloRide(
                  current,
                  running: current.journal == library?.active,
                  onOpen: () async {
                    await onOpen!(current);
                    if (context.mounted) await refresh();
                  },
                ),
              ),
            if (records.isNotEmpty)
              _overview(context, records, track)
            else if (filter.filtered)
              EmptyStatePlaceholder(
                icon: Icons.search_off_rounded,
                title: 'Aucun trajet pour cette sélection.',
                subtitle: filter.input.text.trim().isNotEmpty
                    ? 'Essayez un autre lieu, une moto ou une période.'
                    : 'Essayez un autre mois ou changez de filtre.',
                actionLabel: 'Effacer les filtres',
                actionIcon: Icons.filter_alt_off_rounded,
                onAction: () {
                  filter.reset();
                  changed();
                },
              )
            else if (scope == JournalScope.solo &&
                current == null &&
                onOpen != null)
              const EmptySoloHistory()
            else if (scope != JournalScope.solo || current == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    Text(
                      focused
                          ? 'Aucun trajet correspondant dans le carnet.'
                          : localOnly && scope != JournalScope.solo
                          ? 'Seules les balades privées sont disponibles sur ce téléphone.'
                          : 'Aucun trajet enregistré dans cette sélection.',
                    ),
                    if (!focused && !localOnly && onOpen == null)
                      TextButton.icon(
                        onPressed: () async {
                          await openPersonal(context);
                          if (context.mounted) await refresh();
                        },
                        icon: const Icon(Icons.add_road_rounded),
                        label: const Text('Partir rouler'),
                      ),
                  ],
                ),
              ),
            if (!embedded && library?.session != null)
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.bookmarks_outlined),
                    label: const Text('Collections'),
                    onPressed: () => _collect(context, records.firstOrNull),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.explore_outlined),
                    label: const Text('Explorer de nouvelles routes'),
                    onPressed: () => _explore(context, records.firstOrNull),
                  ),
                ],
              ),
            if (focused && records.isNotEmpty) ...[
              title('Mes découvertes'),
              ContentReveal(
                ready: track != null,
                child: _discoveries(context, track),
              ),
              if (medals.isNotEmpty) ...[
                title('Badges obtenus'),
                Material(
                  color: c.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(18),
                  child: Column(
                    children: [
                      for (final medal in medals)
                        ListTile(
                          leading: Icon(medal.icon, color: c.secondary),
                          title: Text(medal.title),
                          subtitle: Text(medal.goal),
                        ),
                    ],
                  ),
                ),
              ],
              title(
                journeyId == null
                    ? 'Trajets de cette sortie'
                    : journeyId! < 0
                    ? 'Ma balade privée'
                    : records.any((r) => r.cycle != null)
                    ? 'Monture utilisée'
                    : 'Moto utilisée',
              ),
            ],
            if (!embedded &&
                !focused &&
                !localOnly &&
                !filter.filtered &&
                (book.bikes.isNotEmpty ||
                    !book.records.any((r) => r.cycle != null)) &&
                scope == JournalScope.all) ...[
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
                  leading: Icon(Icons.two_wheeler_rounded, color: c.secondary),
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
            if (!embedded && !focused && records.isNotEmpty) ...[
              title('Mes découvertes'),
              ContentReveal(
                ready: track != null,
                child: _discoveries(context, track),
              ),
              title('Trajets enregistrés'),
            ],
          ],
          row: (index) {
            final r = records[index];
            return Column(
              key: ValueKey(r.id),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (filter.order.chronological &&
                    !focused &&
                    (index == 0 ||
                        !DateUtils.isSameMonth(
                          records[index - 1].date,
                          r.date,
                        )))
                  RideHistorySection(journalMonth(r.date), first: index == 0),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _tile(context, r, rides[r.id]),
                ),
              ],
            );
          },
          footer: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Text(
              'OpenFreeMap · © OpenMapTiles · © OpenStreetMap',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverviewPanel extends StatelessWidget {
  const _OverviewPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final stats = Padding(padding: const EdgeInsets.all(18), child: child);
    if (!c.isClub) return stats;
    final finish = theme.extension<ClubFinish>();
    return ColoredBox(
      color: c.secondaryContainer,
      child: CustomPaint(
        painter: finish == null
            ? null
            : ClubHeaderPainter(finish, c.secondary, null),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                c.primaryContainer,
                c.primaryContainer.withValues(alpha: .8),
                c.primaryContainer.withValues(alpha: 0),
              ],
              stops: const [0, .35, 1],
            ),
          ),
          child: stats,
        ),
      ),
    );
  }
}

/// Keep the same visible ride when club recordings are inserted ahead of it.
/// A sliver on either side of the anchor keeps both directions lazy even if
/// several years of rides arrive in one response.
class _JournalView extends StatefulWidget {
  const _JournalView({
    required this.records,
    required this.nested,
    required this.partial,
    required this.scope,
    required this.revision,
    required this.header,
    required this.row,
    required this.footer,
  });
  final List<Recording> records;
  final bool nested, partial;
  final JournalScope scope;
  final Object revision;
  final List<Widget> header;
  final Widget Function(int) row;
  final Widget footer;

  @override
  State<_JournalView> createState() => _JournalViewState();
}

class _JournalViewState extends State<_JournalView> {
  final _first = GlobalKey();
  int? _anchor;
  double _fraction = 0;

  @override
  void didUpdateWidget(_JournalView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scope != oldWidget.scope ||
        widget.revision != oldWidget.revision) {
      _anchor = null;
      return;
    }
    if (!oldWidget.partial ||
        widget.partial ||
        widget.scope != JournalScope.all) {
      return;
    }
    final context = _first.currentContext;
    final list = context?.findRenderObject();
    if (context == null ||
        list is! RenderSliverList ||
        !list.attached ||
        list.geometry == null ||
        list.constraints.scrollOffset <= 0) {
      return;
    }
    final scroll = Scrollable.of(context).position;
    if (scroll.pixels <= 0 || scroll.viewportDimension <= 0) return;
    for (
      var child = list.firstChild;
      child != null;
      child = list.childAfter(child)
    ) {
      final top = list.childMainAxisPosition(child);
      if (top < 0) continue;
      if (top < scroll.viewportDimension * .75) {
        _anchor = oldWidget.records[list.indexOf(child)].id;
        _fraction = top / scroll.viewportDimension;
      }
      break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final indices = {for (final (i, r) in widget.records.indexed) r.id: i};
    final split = indices[_anchor];
    final center = split == null ? null : ValueKey(_anchor);
    final start = split ?? 0;
    Widget records({required bool before}) => SliverPadding(
      key: before ? null : center,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.builder(
        key: widget.partial ? _first : null,
        itemCount: before ? start : widget.records.length - start,
        findChildIndexCallback: (key) {
          final i = key is ValueKey<int> ? indices[key.value] : null;
          if (i == null || before != (i < start)) return null;
          return before ? start - i - 1 : i - start;
        },
        itemBuilder: (_, index) =>
            widget.row(before ? start - index - 1 : start + index),
      ),
    );
    return CustomScrollView(
      key: ValueKey(center),
      primary: widget.nested,
      center: center,
      anchor: center == null ? 0 : _fraction,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (widget.nested)
          SliverOverlapInjector(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          sliver: SliverList.list(
            children: center == null
                ? widget.header
                : widget.header.reversed.toList(),
          ),
        ),
        if (start > 0) records(before: true),
        records(before: false),
        if (widget.records.isNotEmpty) SliverToBoxAdapter(child: widget.footer),
      ],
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
