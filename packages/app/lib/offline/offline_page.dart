import 'dart:convert';

import 'package:hollybike/auto/auto_tracks.dart';
import 'package:hollybike/event/trip/travel_documents.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/profile/rider/rider_map.dart';
import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';

import '../event/trip/trip.dart';
import '../event/trip/agenda.dart';
import 'entry.dart';
import 'guide_pack.dart';
import 'journal_summary.dart';
import 'library.dart';
import 'offline_map.dart';
import 'mountain_exit.dart';
import 'rescue/coverage_card.dart';
import 'device_trial.dart';
import 'pack.dart';
import 'recording.dart';
import 'saved_group_plans.dart';
import 'saved_station.dart';

import 'package:hollybike/cycling/cycle_picker.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/journey/roadbook/cycle_places.dart';

String _date(DateTime time) =>
    DateFormat('d MMM yyyy · HH:mm', 'fr_FR').format(time);
String _size(Pack p) {
  final bytes = p.size;
  if (bytes < 1000) return '$bytes o';
  final value = NumberFormat('0.#', 'fr_FR');
  return bytes < 1000000
      ? '${value.format(bytes / 1000)} ko'
      : '${value.format(bytes / 1000000)} Mo';
}

const _network =
    'Connexion nécessaire pour le suivi du groupe en direct, la météo et les prix actualisés. Le recalcul local dépend de la zone téléchargée.';
Future<bool> _confirm(
  BuildContext context,
  String title,
  String body,
  String action, {
  bool destructive = false,
}) async =>
    await showGlassConfirmationDialog(
      context: context,
      title: title,
      message: body,
      confirmLabel: action,
      destructiveConfirm: destructive,
    ) ==
    true;

class DownloadsPage extends StatelessWidget {
  final OfflineLibrary library;
  const DownloadsPage({super.key, required this.library});

  @override
  Widget build(BuildContext context) {
    final l = library;
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) {
        final copies = <(int, String?)>{
          if (l.downloading != null) (l.downloading!, l.downloadingDay),
          for (final id in l.packs.keys) (id, null),
          ...l.dayPacks.keys,
        };
        final journals = l.recordings.where(
          (r) => !l.packs.containsKey(r.event),
        );
        return EventWorkspace(
          title: 'Hors connexion',
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              if (l.message != null && l.downloading == null)
                _Notice(l.message!),
              if (!l.ready && l.message == null && !l.closed)
                const LinearProgressIndicator(),
              if (copies.isNotEmpty) ...[
                const EventSectionTitle('Mes sorties'),
                const SizedBox(height: 10),
                RideActions(
                  children: [
                    for (final (id, date) in copies)
                      _CopyLink(library: l, event: id, day: date),
                  ],
                ),
                const SizedBox(height: 18),
              ],
              for (final log in journals) ...[
                _Journal(library: l, log: log),
                const SizedBox(height: 12),
              ],
              if (l.ready && !l.closed)
                SavedGroupPlans(key: ObjectKey(l), library: l),
              if (l.ready && !l.closed && l.session != null)
                SavedTravelFolders(key: ObjectKey(l.root), library: l),
              if (l.ready && !l.closed && copies.isEmpty && journals.isEmpty)
                const EmptyStatePlaceholder(
                  title: 'Aucune sortie téléchargée',
                  icon: Icons.download_for_offline_outlined,
                  subtitle: 'Depuis une sortie à laquelle vous participez, choisissez « Télécharger la sortie ».',
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CopyLink extends StatelessWidget {
  final OfflineLibrary library;
  final int event;
  final String? day;
  const _CopyLink({
    required this.library,
    required this.event,
    required this.day,
  });

  @override
  Widget build(BuildContext context) {
    final l = library;
    final pack = l.copyOf(event, day);
    final downloading = l.downloading == event && l.downloadingDay == day;
    final tracking = l.active?.event == event;
    final stale = pack != null && l.outdatedTrip(pack);
    final c = Theme.of(context).colorScheme;
    return RideAction(
      icon: downloading
          ? Icons.downloading_rounded
          : tracking
          ? Icons.gps_fixed
          : stale || pack?.complete == false
          ? Icons.warning_amber_rounded
          : Icons.offline_pin_outlined,
      label: pack?.title ?? 'Téléchargement en cours',
      detail: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          if (pack != null) Text(_date(pack.date)),
          if (downloading) ...[
            Text(l.task),
            LinearProgressIndicator(value: l.progress, color: c.secondary),
          ] else if (pack != null) ...[
            Text(
              [
                if (tracking)
                  'GPS en cours'
                else if (l.recordings.any((r) => r.event == event))
                  'Trajet sur le téléphone',
                if (stale)
                  'Programme modifié'
                else if (!pack.complete)
                  'Copie partielle'
                else
                  'Disponible',
                _size(pack),
              ].join(' · '),
              style: TextStyle(
                color: stale || !pack.complete ? c.tertiary : c.secondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text('Copie du ${_date(pack.saved)}'),
          ],
        ],
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => OfflinePage(library: l, event: event, day: day),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final String message;
  const _Notice(this.message);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      liveRegion: true,
      child: Row(
        spacing: 10,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: Theme.of(context).colorScheme.secondary,
          ),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    ),
  );
}

// Progress and cancellation are at the start of the list, which can be
// several screens above the download button when text is enlarged.
void _download(
  BuildContext context,
  OfflineLibrary library,
  int event,
  String? day,
) {
  final position = Scrollable.of(context).position;
  if (position.pixels > position.minScrollExtent) {
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(position.minScrollExtent);
    } else {
      position.animateTo(
        position.minScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }
  library.download(event, day: day);
}

class OfflinePage extends StatelessWidget {
  final OfflineLibrary library;
  final int event;
  final String? day;
  const OfflinePage({
    super.key,
    required this.library,
    required this.event,
    this.day,
  });

  @override
  Widget build(BuildContext context) {
    final l = library;
    final theme = Theme.of(context), c = theme.colorScheme;
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) {
        final pack = l.copyOf(event, day),
            busy = l.downloading == event && l.downloadingDay == day;
        final logs = l.recordings.where((log) => log.event == event);
        return EventWorkspace(
          title: 'Hors connexion',
          actions: [
            if (pack != null && !busy)
              IconButton(
                tooltip: 'Retirer la copie',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!l.canChangeMap(event)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Mettez le GPS en pause et terminez le suivi en direct avant de retirer la carte.',
                        ),
                      ),
                    );
                    return;
                  }
                  if (await _confirm(
                    context,
                    'Retirer la copie de la sortie ?',
                    logs.isEmpty
                        ? 'Seule la copie sur ce téléphone sera supprimée.'
                        : 'Les cartes et le programme seront retirés. Vos journaux GPS resteront dans Hors connexion.',
                    'Retirer',
                    destructive: true,
                  )) {
                    await l.remove(pack);
                    if (context.mounted && l.copyOf(event, day) == null) {
                      Navigator.pop(context);
                    }
                  }
                },
              ),
          ],
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
            children: [
              if (l.message != null && l.downloading == null)
                _Notice(l.message!),
              if (busy) ...[
                EventPanel(
                  highlighted: true,
                  child: Column(
                    spacing: 12,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l.task,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          Text(
                            '${(l.progress * 100).round()} %',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: c.secondary,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Annuler le téléchargement',
                            onPressed: l.cancel,
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      LinearProgressIndicator(
                        value: l.progress,
                        color: c.secondary,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (l.ready && !l.closed && l.session != null && day != null) ...[
                RideActions(
                  children: [
                    RideAction(
                      icon: Icons.folder_copy_outlined,
                      label: 'Mes documents',
                      detail: const Text(
                        'Billets, adresses et solutions de repli',
                      ),
                      onTap: () => showTravelFolder(context, l, event, day),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (l.ready && !l.closed && day == null)
                SavedGroupPlans(
                  key: ValueKey((l, event)),
                  library: l,
                  event: event,
                ),
              if (pack == null && logs.isNotEmpty) ...[
                for (final log in logs) ...[
                  _Journal(library: l, log: log),
                  const SizedBox(height: 12),
                ],
                if (!busy && l.canChangeMap(event))
                  Builder(
                    builder: (context) => OutlinedButton.icon(
                      onPressed: l.ready && l.downloading == null
                          ? () => _download(context, l, event, day)
                          : null,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text(
                        'Télécharger la carte',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ] else if (pack == null &&
                  day == null &&
                  l.completed.any((key) => key.$1 == event)) ...[
                const EmptyStatePlaceholder(
                  icon: Icons.cloud_done_outlined,
                  title: 'Trajet synchronisé',
                  subtitle: 'Retrouvez votre trajet dans le carnet de route.',
                ),
              ] else if (pack == null) ...[
                if (!busy &&
                    MediaQuery.sizeOf(context).height >= 640 &&
                    MediaQuery.textScalerOf(context).scale(14) <= 18) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: HomeLandscape(now: DateTime.now(), sky: Sky.clear),
                  ),
                  const SizedBox(height: 14),
                ],
                Text(
                  day == null
                      ? 'Prêt pour les zones blanches'
                      : tripLabel(day!),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  day == null
                      ? 'Gardez la sortie sur votre téléphone et enregistrez votre trajet sans réseau.'
                      : 'Seule cette journée sera téléchargée, sans remplacer vos autres copies.',
                ),
                const SizedBox(height: 14),
                EventPanel(
                  child: Column(
                    spacing: 14,
                    children: [
                      for (final (icon, label) in [
                        if (day != null)
                          (
                            Icons.hotel_outlined,
                            'Horaires, réservations et chambres',
                          ),
                        (
                          Icons.terrain_outlined,
                          'Carte et relief autour du parcours',
                        ),
                        (Icons.route_outlined, 'Tracés, étapes et rendez-vous'),
                        (
                          Icons.groups_outlined,
                          'Participants et rôles du groupe',
                        ),
                        (
                          Icons.local_gas_station_outlined,
                          'Stations et derniers prix connus',
                        ),
                      ])
                        Row(
                          spacing: 12,
                          children: [
                            Icon(icon, color: c.secondary, size: 21),
                            Expanded(
                              child: Text(
                                label,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Privilégiez le Wi-Fi. Le niveau de détail de la carte dépend de la longueur de la sortie.',
                ),
                if (!busy) ...[
                  const SizedBox(height: 16),
                  Builder(
                    builder: (context) => FilledButton.icon(
                      onPressed:
                          l.ready &&
                              l.downloading == null &&
                              l.canChangeMap(event)
                          ? () => _download(context, l, event, day)
                          : null,
                      icon: const Icon(Icons.download_rounded),
                      label: Text(
                        day == null
                            ? 'Télécharger la sortie'
                            : 'Télécharger la journée',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ] else ...[
                _Saved(key: ValueKey(pack.dir.path), library: l, pack: pack),
              ],
              const SizedBox(height: 16),
              Text(
                _network,
                style: TextStyle(
                  color: c.onPrimaryContainer,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Saved extends StatefulWidget {
  final OfflineLibrary library;
  final Pack pack;
  const _Saved({super.key, required this.library, required this.pack});
  @override
  State<_Saved> createState() => _SavedState();
}

class _SavedState extends State<_Saved> {
  int index = 0;
  String? _pinned;
  bool _pinning = false;
  final _routeKey = GlobalKey();
  RiderAtlas? atlas;
  Pack get pack => widget.pack;
  OfflineLibrary get library => widget.library;
  @override
  void initState() {
    super.initState();
    final selected = pack.steps.indexWhere(
      (s) => library.recordings.any(
        (r) => r.event == pack.id && r.step == s['id'],
      ),
    );
    _select(selected < 0 ? 0 : selected);
    if (library.ready) {
      pinnedAutoStep(library.root).then((value) {
        if (mounted && !_pinning) setState(() => _pinned = value);
      });
    }
  }

  Future<void> _pin() async {
    if (_pinning || library.closed || !library.ready) return;
    final id = autoStep(pack, index);
    final next = _pinned == id ? null : id;
    setState(() => _pinning = true);
    try {
      await pinAutoStep(library.root, next);
      if (mounted) setState(() => _pinned = next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible de modifier l’étape épinglée.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _pinning = false);
    }
  }

  Future<void> _select(int i) async {
    setState(() {
      index = i;
      atlas = null;
    });
    RiderAtlas result;
    try {
      final lines = await pack.lines(i);
      result = RiderAtlas(
        traces: {
          if (lines.isNotEmpty)
            i: [
              for (final List line in lines)
                [
                  for (final List p in line)
                    ((p[0] as num).toDouble(), (p[1] as num).toDouble()),
                ],
            ],
        },
      );
    } catch (_) {
      result = const RiderAtlas();
    }
    if (mounted && index == i) setState(() => atlas = result);
  }

  void _map([List? focus]) {
    if (atlas == null || atlas!.traces.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OfflineMap(
          pack: pack,
          index: index,
          atlas: atlas!,
          library: library,
          focus: focus,
        ),
      ),
    );
  }

  Future<void> _guide() async {
    final selected = index;
    final step = pack.steps[selected];
    final lines = await pack.lines(selected);
    if (!mounted || lines.isEmpty || library.closed || selected != index) {
      return;
    }
    final line = lines.length == 1
        ? 0
        : await showRideSheet<int>(
            context: context,
            builder: (sheet) => ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: lines.length + 1,
              itemBuilder: (_, row) {
                if (row == 0) {
                  return RideSheetHeader(
                    title: 'Choisir un tronçon',
                    subtitle: step['name'],
                    icon: Icons.route_rounded,
                  );
                }
                final i = row - 1;
                return RideSheetOption(
                  icon: Icons.navigation_rounded,
                  title:
                      'Tronçon $row · ${kilometers((lines[i].last[2] as num).round())}',
                  onTap: () => Navigator.pop(sheet, i),
                );
              },
            ),
          );
    if (line == null || !mounted || library.closed || selected != index) return;
    final activity = step['activity'] ?? pack.data['activity'] ?? 'moto';
    final cycle = activity == 'moto' ? null : await _cycle(activity);
    if (!mounted ||
        library.closed ||
        selected != index ||
        activity != 'moto' && cycle == null) {
      return;
    }
    await openGuidance(
      context,
      activity: activity,
      kph: cycle?.kph,
      title: step['name'],
      eventId: pack.id,
      stepId: step['id'],
      offline: true,
      saved: GuidePack(library, pack),
      track: Future.value(
        jsonEncode({
          'points': lines[line],
          'activity': activity,
          'kph': ?cycle?.kph,
          if (lines.length == 1) 'schedule': ?step['schedule'],
          'navigation': ?(step['navigation'] as List?)?.elementAtOrNull(line),
        }),
      ),
    );
  }

  Future<CycleProfile?> _cycle(String activity) async {
    final log = library.journal(
      pack.id,
      pack.steps.elementAtOrNull(index)?['id'],
    );
    if (log != null) return CycleProfile.read(log.meta);
    final session = library.session;
    if (session == null) return null;
    return chooseCycle(context, session, activity: activity);
  }

  Future<void> _places(String activity) async {
    final selected = index;
    final lines = await pack.lines(selected);
    if (!mounted || selected != index || library.closed) return;
    await openCyclePlaces(
      context,
      [
        for (final p in lines.firstOrNull ?? [])
          [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
      ],
      saved: pack.cyclePlaces,
      activity: activity,
    );
  }

  Future<void> _start() async {
    final selected = index;
    final activity =
        pack.steps.elementAtOrNull(index)?['activity'] ??
        pack.data['activity'] ??
        'moto';
    final cycle = activity == 'moto' ? null : await _cycle(activity);
    if (!mounted ||
        library.closed ||
        selected != index ||
        activity != 'moto' && cycle == null) {
      return;
    }
    if (await _confirm(
          context,
          'Enregistrer mon parcours ?',
          'Votre GPS sera enregistré sur ce téléphone, même écran éteint. Aucune position ne sera diffusée en direct. Après validation, le trajet sera envoyé à HollyBike dès que possible.',
          'Démarrer',
        ) &&
        mounted) {
      if (selected != index || library.closed) return;
      await library.start(pack, index, cycle: cycle);
      if (mounted && library.active == null && library.message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(library.message!)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final l = library, p = pack;
    final step = p.steps.isEmpty ? null : p.steps[index];
    final activity = step?['activity'] ?? p.data['activity'] ?? 'moto';
    final logs = l.recordings.where((r) => r.event == p.id);
    final locked =
        step?['locked'] == true ||
        l.completed.contains((p.id, step?['id'] as int?));
    final available = atlas != null && atlas!.traces.isNotEmpty;
    final allMeters = p.steps.fold<int>(
      0,
      (n, s) => n + (s['meters'] as int? ?? 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        EventPanel(
          highlighted: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Row(
                spacing: 8,
                children: [
                  Icon(
                    p.complete
                        ? Icons.offline_pin
                        : Icons.warning_amber_rounded,
                    color: p.complete ? c.secondary : c.tertiary,
                    size: 20,
                  ),
                  Expanded(
                    child: Text(
                      '${p.complete ? 'Disponible hors ligne' : 'Copie partielle'} · ${_size(p)}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: p.complete ? c.secondary : c.tertiary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                p.title,
                style: theme.textTheme.titleLarge?.copyWith(fontSize: 21),
              ),
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: c.secondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _date(p.date),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              if (p.steps.isNotEmpty && p.steps.first['from'] != '')
                Text('Départ · ${p.steps.first['from']}'),
              if ((p.data['description'] as String?)?.trim().isNotEmpty == true)
                Text(
                  p.data['description'],
                  style: TextStyle(color: c.onPrimaryContainer, height: 1.4),
                ),
              Text(
                'Organisation · ${p.data['organizer']}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Divider(height: 8, color: c.onPrimary.withValues(alpha: .12)),
              Text(
                'Copie du ${_date(p.saved)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.onPrimaryContainer,
                ),
              ),
              if (p.missing.isNotEmpty)
                Text(
                  p.missing.join(' · '),
                  style: TextStyle(color: c.tertiary),
                ),
              if (l.outdatedTrip(p))
                Text(
                  'Le programme a changé. Actualisez cette copie dès que possible.',
                  style: TextStyle(color: c.tertiary),
                ),
              if (l.downloading != p.id || l.downloadingDay != p.day)
                OutlinedButton.icon(
                  onPressed: l.downloading == null && l.canChangeMap(p.id)
                      ? () => _download(context, l, p.id, p.day)
                      : null,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text(
                    'Actualiser la copie',
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
        if (p.trip case final plan?)
          for (final entry in plan.days)
            EventPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  TripAgenda(day: entry, plan: plan, heading: true),
                  if (p.day == null)
                    for (final (i, route) in p.steps.indexed)
                      if (route['day'] == entry.date)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.route_outlined),
                          label: Text(route['name']),
                          onPressed: () async {
                            await _select(i);
                            if (!mounted || index != i) return;
                            final target = _routeKey.currentContext;
                            if (target != null && target.mounted) {
                              await Scrollable.ensureVisible(
                                target,
                                duration: MediaQuery.disableAnimationsOf(target)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 300),
                                curve: Curves.easeOutCubic,
                              );
                            }
                          },
                        ),
                ],
              ),
            ),
        if (p.steps.isNotEmpty) ...[
          Text(
            'Itinéraire${allMeters > 0 ? ' · ${kilometers(allMeters)}' : ''}',
            key: _routeKey,
            style: theme.textTheme.titleMedium,
          ),
          if (step != null && step['edition'] != null)
            Text(
              'Copie téléchargée · Version ${step['edition']}',
              style: theme.textTheme.bodySmall,
            ),
          if (p.steps.length > 1)
            RideChoiceField<int>(
              label: 'Étape',
              icon: Icons.route_outlined,
              options: {
                for (final (i, s) in p.steps.indexed)
                  i: '${i + 1} · ${s['name']}',
              },
              value: index,
              onChanged: _select,
            ),
          EventPanel(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (available)
                  Semantics(
                    button: true,
                    label: 'Ouvrir la carte hors connexion',
                    child: GestureDetector(
                      onTap: _map,
                      child: SizedBox(
                        height: 174,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AtlasSketch(key: ValueKey(index), atlas: atlas!),
                            Positioned(
                              top: 12,
                              right: 12,
                              child: CircleAvatar(
                                radius: 20,
                                backgroundColor: c.primaryContainer,
                                foregroundColor: c.secondary,
                                child: const Icon(Icons.open_in_full, size: 19),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (atlas == null) const LinearProgressIndicator(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    spacing: 8,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        [
                          step!['name'],
                          if (step['meters'] != null)
                            kilometers(step['meters']),
                        ].join(' · '),
                        style: theme.textTheme.titleSmall,
                      ),
                      if (p.day == null && step['day'] != null)
                        Text(
                          tripLabel(step['day']),
                          style: TextStyle(color: c.secondary),
                        ),
                      if (step['to'] != '') Text('Arrivée · ${step['to']}'),
                      if (step['schedule'] != null)
                        for (final stop in step['schedule'])
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 12,
                              children: [
                                Text(
                                  DateFormat('HH:mm').format(
                                    p.date.add(
                                      Duration(
                                        seconds:
                                            step['offset'] + stop['arrival'],
                                      ),
                                    ),
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    [
                                      stop['name'],
                                      if (stop['pause'] > 0)
                                        "${stop['pause']} min",
                                    ].join(' · '),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      if (available)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.navigation_rounded),
                          label: const Text(
                            'Guidage hors connexion',
                            textAlign: TextAlign.center,
                          ),
                          onPressed: _guide,
                        ),
                      if (available && library.session != null)
                        TextButton.icon(
                          onPressed: _pinning ? null : _pin,
                          icon: Icon(
                            _pinned == autoStep(pack, index)
                                ? Icons.push_pin
                                : Icons.push_pin_outlined,
                          ),
                          label: Text(
                            _pinned == autoStep(pack, index)
                                ? 'Désépingler d’Android Auto'
                                : 'Épingler sur Android Auto',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      if (available)
                        TextButton.icon(
                          onPressed: _map,
                          icon: const Icon(Icons.open_in_full, size: 16),
                          label: Text(
                            p.map['vector'] < 7
                                ? 'Voir le tracé simplifié'
                                : 'Ouvrir la carte',
                          ),
                        )
                      else if (atlas != null)
                        const Text('Tracé indisponible'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        for (final log in logs) _Journal(library: l, log: log),
        if (!p.rest && !logs.any((r) => r.step == step?['id']))
          if (locked)
            const Text('Cette étape possède déjà un enregistrement.')
          else
            FilledButton.icon(
              onPressed: l.starting || l.active != null || l.downloading == p.id
                  ? null
                  : _start,
              icon: const Icon(Icons.gps_fixed),
              label: const Text('Enregistrer mon trajet'),
            ),
        if (l.active != null && l.active!.event != p.id)
          const Text('Un enregistrement est en cours sur une autre sortie.'),
        const EventSectionTitle('Sur place'),
        RideActions(
          children: [
            if (!p.rest && activity != 'moto')
              if (p.data['cyclePlaces'] == null)
                const ListTile(
                  enabled: false,
                  leading: RideIconTile(Icons.water_drop_outlined),
                  title: Text('Ravitaillement vélo'),
                  subtitle: Text('Téléchargement indisponible'),
                )
              else
                RideAction(
                  icon: Icons.water_drop_outlined,
                  label: 'Ravitaillement vélo',
                  detail: Text('${p.cyclePlaces.length} lieux enregistrés'),
                  onTap: () => _places(activity),
                )
            else if (!p.rest)
              RideAction(
                icon: Icons.local_gas_station_outlined,
                label: 'Stations et prix',
                detail: Text(
                  '${p.stations.length} station${p.stations.length > 1 ? 's' : ''}',
                ),
                onTap: () => _details(true),
              ),
            RideAction(
              icon: Icons.groups_outlined,
              label: 'Mon groupe',
              detail: Text(
                '${p.people.length} participant${p.people.length > 1 ? 's' : ''}',
              ),
              onTap: () => _details(false),
            ),
          ],
        ),
        const EventSectionTitle('Préparer le hors connexion'),
        if (p.steps.isNotEmpty)
          Theme(
            data: theme.copyWith(
              cardTheme: theme.cardTheme.copyWith(
                margin: EdgeInsets.zero,
                color: c.primaryContainer,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: c.onPrimary.withValues(alpha: .10)),
                ),
              ),
            ),
            child: CoverageCard(key: ValueKey(p.dir.path), pack: p, library: l),
          ),
        RideActions(
          children: [
            RideAction(
              icon: Icons.landscape_outlined,
              label: 'Points de sortie du massif',
              detail: const Text('Accès, notes et dernière mesure GPS'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => MountainExit(
                    library: l,
                    pack: p,
                    focus: available ? _map : null,
                  ),
                ),
              ),
            ),
            RideAction(
              icon: Icons.battery_saver_outlined,
              label: 'Autonomie du téléphone',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => DeviceTrial(library: l, event: p.id),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _details(bool gas) async {
    final entries = gas ? pack.stations : pack.people;
    final date = pack.data['prices'];
    final searchable = entries.length > 6;
    final canOpen =
        gas && atlas?.traces.isNotEmpty == true && pack.map['vector'] >= 7;
    String describe(Map<String, dynamic> e) => [
      if (e['organizer'] == true) 'Organisation',
      e['role'],
      if (e['pace'] != null) e['pace'],
    ].join(' · ');
    late final keywords = [
      for (final entry in entries)
        foldSearch(
          gas
              ? [
                  entry['brand'] ?? '',
                  entry['ville'],
                  entry['adresse'],
                  ...(entry['fuels'] as Map).keys,
                ].join(' ')
              : '${entry['name']} ${describe(entry)}',
        ),
    ];
    var query = '';
    final point = await showRideSheet<List>(
      context: context,
      builder: (sheet) => StatefulBuilder(
        builder: (context, update) {
          final terms = query.split(' ');
          final rows = query.isEmpty
              ? entries
              : [
                  for (final (i, words) in keywords.indexed)
                    if (terms.every(words.contains)) entries[i],
                ];
          return CustomScrollView(
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: RideSheetHeader(
                  icon: gas
                      ? Icons.local_gas_station_rounded
                      : Icons.groups_rounded,
                  title: gas ? 'Stations et prix' : 'Mon groupe',
                  subtitle: gas
                      ? 'Derniers prix connus, à vérifier sur place.${date == null ? '' : '\nCatalogue du ${_date(DateTime.fromMillisecondsSinceEpoch(date))}'}'
                      : 'Copie du ${_date(pack.saved)}',
                ),
              ),
              if (searchable)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: RideSheetSearch(
                      hint: gas
                          ? 'Ville, enseigne, carburant…'
                          : 'Nom, rôle, allure…',
                      onChanged: (text) =>
                          update(() => query = foldSearch(text)),
                    ),
                  ),
                ),
              if (rows.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      query.isNotEmpty
                          ? 'Aucun résultat pour cette recherche.'
                          : gas
                          ? 'Aucune station enregistrée.'
                          : 'Groupe indisponible.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final e = rows[i];
                  if (!gas) {
                    return RideSheetOption(
                      icon: e['organizer']
                          ? Icons.star_rounded
                          : Icons.person_outline,
                      title: e['name'],
                      subtitle: describe(e),
                      onTap: null,
                    );
                  }
                  return SavedStation(
                    data: e,
                    locate: canOpen
                        ? () => Navigator.pop(sheet, e['point'])
                        : null,
                  );
                },
              ),
            ],
          );
        },
      ),
    );
    if (point != null && mounted && !library.closed) _map(point);
  }
}

class _Journal extends StatelessWidget {
  final OfflineLibrary library;
  final Recording log;
  const _Journal({required this.library, required this.log});
  @override
  Widget build(BuildContext context) {
    final l = library, r = log;
    final state = r.shared
        ? context.select<MyPositionBloc, MyPositionState>((b) => b.state)
        : null;
    final sharing =
        !r.pending && state?.isRunning == true && state?.eventId == r.event;
    final active = l.active == r || sharing, sending = l.sending == r;
    final theme = Theme.of(context);
    final count = r.fixes.length;
    return EventPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(r.name, style: theme.textTheme.titleMedium),
          Text(
            active
                ? (sharing ? 'Partage en direct' : 'GPS en cours')
                : sending
                ? 'Synchronisation…'
                : r.pending
                ? 'En attente d’envoi'
                : 'Enregistrement interrompu',
            style: TextStyle(
              color: theme.colorScheme.secondary,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            count == 0
                ? 'En attente du GPS…'
                : '${NumberFormat.decimalPattern('fr_FR').format(count)} point${count > 1 ? 's' : ''} sur le téléphone',
          ),
          JournalSummary(log: r, active: active),
          if (l.errors[r] != null) ...[
            Text(l.errors[r]!),
            if (l.conflicts.contains(r))
              OutlinedButton.icon(
                onPressed: () => compareJournal(context, l, r),
                icon: const Icon(Icons.difference_outlined),
                label: const Text('Comparer les étapes'),
              ),
          ],
          if (!active && !r.pending && count > 0)
            Text(
              'Dernier point · ${_date(DateTime.fromMillisecondsSinceEpoch(r.fixes.last.first))}',
            ),
          if (!active && !r.pending && !r.full)
            OutlinedButton(
              onPressed: l.starting || l.active != null
                  ? null
                  : () => l.resumeLocal(r),
              child: const Text('Reprendre le GPS sans partage'),
            ),
          if (r.pending)
            OutlinedButton(
              onPressed: l.sending != null
                  ? null
                  : () => l.sync(manual: true, only: r),
              child: const Text('Reprendre l’envoi'),
            )
          else
            FilledButton(
              onPressed: l.starting || (!sharing && count < 2)
                  ? null
                  : () async {
                      if (await _confirm(
                            context,
                            'Terminer le trajet ?',
                            'HollyBike synchronisera le tracé avec votre compte et cette sortie dès que la connexion sera disponible.',
                            'Terminer',
                          ) &&
                          context.mounted) {
                        if (sharing) {
                          await finishJournal(
                            context,
                            r.event,
                            r.step,
                            show: false,
                          );
                        } else {
                          await l.finish(r);
                        }
                      }
                    },
              child: const Text('Terminer le trajet'),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              if (!active && count >= 2)
                TextButton.icon(
                  icon: const Icon(Icons.file_download_outlined),
                  onPressed: () async {
                    try {
                      await r.export();
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Export impossible.')),
                        );
                      }
                    }
                  },
                  label: const Text('Exporter GPX'),
                ),
              if (!sharing)
                TextButton(
                  onPressed: sending || l.starting
                      ? null
                      : () async {
                          if (await _confirm(
                                context,
                                'Supprimer le tracé local ?',
                                'Les points de cet enregistrement seront définitivement perdus sur ce téléphone.',
                                'Supprimer',
                                destructive: true,
                              ) &&
                              context.mounted) {
                            await l.discard(r);
                          }
                        },
                  child: Text(
                    active ? 'Abandonner' : 'Supprimer',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
