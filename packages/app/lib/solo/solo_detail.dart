import 'dart:async';
import 'dart:io';

import 'package:hollybike/cycling/cycle_motion.dart';
import 'package:hollybike/journey/roadbook/cycle_places.dart';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/event/widgets/event_form/event_form_modal.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/fuel/fuel_selection.dart';
import 'package:hollybike/offline/recording.dart' show Recording;
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/screens/ride_mode.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/offline/journal_timeline.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/user_journey/debrief/ride_debrief.dart';
import 'package:hollybike/weather/widgets/radar_screen.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'club_copy.dart';
import 'field_journal.dart';
import 'field_note.dart';
import 'club_copy_screen.dart';
import 'personal_sync_status.dart';
import 'solo_club.dart';
import 'solo_export.dart';
import 'solo_plan.dart';
import 'solo_report.dart';
import 'solo_ride.dart';
import 'solo_trace.dart';

class SoloDetail extends StatefulWidget {
  final OfflineLibrary library;
  final SoloRide ride;
  final bool startInMap;
  const SoloDetail({
    super.key,
    required this.library,
    required this.ride,
    this.startInMap = false,
  });

  @override
  State<SoloDetail> createState() => _SoloDetailState();
}

class _SoloDetailState extends State<SoloDetail> {
  SoloRide get ride => widget.ride;
  OfflineLibrary get library => widget.library;
  bool get running => !ride.saved && library.active == ride.journal;
  bool get valid =>
      mounted && !library.closed && library.soloRides.contains(ride);
  bool _busy = false;
  late bool _openingMap = widget.startInMap;
  String? _error;
  List<Point>? _trace;
  SoloReport? _report;
  bool _loadingReport = false;
  late final _transfer = SoloClub(ride, library.api);
  bool _draft = false, _linked = false;
  Timer? _timer;
  int get _now => DateTime.now().millisecondsSinceEpoch;
  bool get _unknown =>
      running && (!ride.hasReliableFix(_now) || ride.speed == null);
  bool get moving => running && !ride.stoppedAt(_now);

  Future<void> _pauseWhenStopped() async {
    if (!running || _busy || !valid) return;
    if (moving) {
      if (!_unknown) return;
      final confirm = await showGlassConfirmationDialog(
        context: context,
        title: 'Êtes-vous à l’arrêt ?',
        message: 'Le GPS ne permet pas de confirmer votre arrêt. Attendez d’être stationné avant de mettre la balade en pause.',
        confirmLabel: 'Je suis à l’arrêt',
        cancelLabel: 'Continuer à enregistrer',
      );
      if (!valid || !running || confirm != true || (moving && !_unknown)) {
        return;
      }
    }
    await library.pausePersonal(ride);
  }

  @override
  void initState() {
    super.initState();
    if (ride.saved) unawaited(_load());
    // Leave the active journal under the map. Returning from Ride or
    // guidance must not restart the GPS or push a second map.
    if (_openingMap) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!valid) return;
        if (running && ModalRoute.isCurrentOf(context) == true) {
          await _run(
            ride.mode == SoloMode.free ? _openRide : _openGuidance,
            launchMap: true,
          );
        }
        if (mounted) setState(() => _openingMap = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_report == null) {
      _loadingReport = true;
      try {
        final report = await SoloReport.load(ride);
        if (!valid) return;
        _report = report;
        _trace = report.path;
      } catch (_) {
        // An older or incomplete journal may still have usable coordinates.
        if (!valid) return;
        try {
          _trace = await ride.trace();
        } catch (_) {
          _trace = null;
        }
      } finally {
        if (valid) setState(() => _loadingReport = false);
      }
    }
    if (!valid) return;
    try {
      final state = await _transfer.read();
      if (valid) {
        setState(() {
          _draft = state['event'] != null;
          _linked = state['done'] == true;
        });
      }
    } catch (_) {
      if (valid) {
        setState(
          () =>
              _error = 'Impossible de vérifier le brouillon de sortie du club.',
        );
      }
    }
  }

  void _showReport() {
    final report = _report;
    if (!valid || report == null) return;
    if (ride.cycle != null) {
      Navigator.of(context)
          .push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  CycleMotion(ride: ride, report: report, library: library),
            ),
          )
          .then((_) {
            if (valid) {
              _report = null;
              unawaited(_load());
            }
          });
      return;
    }
    showRideSheet<void>(
      context: context,
      builder: (_) => Column(
        children: [
          const RideSheetHeader(
            title: 'Bilan moto',
            subtitle: 'Balade privée · Trajet complet',
            icon: Icons.insights_rounded,
          ),
          Expanded(
            child: RideReport(ride: report.summary, journey: report.journey),
          ),
        ],
      ),
    );
  }

  Future<void> _run(
    Future<void> Function() task, {
    bool launchMap = false,
  }) async {
    if (_busy || !valid || (moving && !(launchMap && ride.lastFix == null))) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } catch (e) {
      if (valid) {
        setState(
          () => _error = switch (e) {
            FormatException() => e.message,
            DioException(response: final response)
                when response?.statusCode == 403 =>
              'Droits insuffisants pour cette association.',
            _ => 'Action interrompue. Vérifiez la connexion ou le stockage et réessayez.',
          },
        );
      }
    } finally {
      if (valid) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    var title = ride.name.characters.take(100).toString();
    final ok = await showGlassConfirmationDialog(
      context: context,
      title: 'Terminer ma balade ?',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            initialValue: title,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Nom de la balade'),
            onChanged: (value) => title = value,
          ),
          const Text(
            'Le tracé GPS et les statistiques seront synchronisés avec votre compte dès que possible. Ils resteront invisibles au club. Les photos restent sur ce téléphone.',
          ),
        ],
      ),
      confirmLabel: 'Enregistrer',
    );
    if (ok != true || !valid || moving) return;
    await library.savePersonal(ride, title: title);
    if (ride.saved) await _load();
  }

  Future<void> _remove() async {
    final ok = await showGlassConfirmationDialog(
      context: context,
      title: 'Supprimer cette balade ?',
      message: ride.saved
          ? 'Le tracé sera supprimé de vos appareils synchronisés. '
                '${ride.photos.isEmpty ? '' : 'Les photos de cette balade sur ce téléphone seront effacées. '}'
                'Les photos des autres téléphones et les sorties du club seront conservées.'
          : 'Le tracé et les photos de cette balade seront effacés de ce téléphone.',
      confirmLabel: 'Supprimer',
      destructiveConfirm: true,
    );
    if (ok != true || !valid || moving) return;
    await library.removePersonal(ride);
    if (mounted && !library.closed && ModalRoute.isCurrentOf(context) == true) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _fieldJournal() async {
    bool canAdd() => valid && !library.starting && !moving;
    if (!canAdd()) return;
    final trace = await ride.trace();
    final notes = await FieldNote.read(ride.dir);
    if (!mounted || !canAdd()) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FieldJournal(
          dir: ride.dir,
          trace: List.of(trace),
          breaks: List.of(ride.breaks),
          notes: notes,
          current: canAdd,
          locked: _draft && !_linked,
        ),
      ),
    );
  }

  Future<void> _photo() async {
    bool canAdd() => valid && !library.starting && !moving;
    if (!canAdd()) return;
    final file = await pickPhoto(
      context,
      purpose: PhotoPurpose.ride,
      maxDimension: 2560,
      canPick: canAdd,
    );
    if (file == null || !canAdd()) return;
    final jpeg = await uploadJpeg(file);
    if (canAdd()) await ride.photo(jpeg);
  }

  void _view(File file) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (photoContext) => Scaffold(
          appBar: AppBar(
            title: const Text('Photo privée'),
            actions: [
              IconButton(
                tooltip: 'Supprimer cette photo',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showGlassConfirmationDialog(
                    context: context,
                    title: 'Supprimer cette photo ?',
                    message: 'La copie du carnet sera supprimée.',
                    confirmLabel: 'Supprimer',
                    destructiveConfirm: true,
                  );
                  if (!mounted || !valid || ok != true) return;
                  try {
                    await file.delete();
                    if (valid) setState(() => ride.photos.remove(file));
                  } on IOException {
                    if (valid) {
                      setState(() => _error = 'Suppression impossible.');
                    }
                  }
                  if (photoContext.mounted &&
                      ModalRoute.isCurrentOf(photoContext) == true) {
                    Navigator.of(photoContext).pop();
                  }
                },
              ),
            ],
          ),
          body: Center(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Image.file(file, frameBuilder: fadeImageFrame),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _convert() async {
    var state = await _transfer.read();
    if (!mounted || !valid) return;
    final creating = state['done'] != true;
    if (creating) {
      final trace = _trace!;
      final pending = _transfer.pendingCopy(trace, state);
      final notes = await FieldNote.read(ride.dir);
      if (!mounted || !valid) return;
      final copy = await Navigator.of(context).push<ClubCopy>(
        MaterialPageRoute(
          builder: (_) => ClubCopyScreen(
            trace: trace,
            breaks: ride.breaks,
            pending: pending,
            dir: ride.dir,
            notes: notes,
          ),
        ),
      );
      if (!mounted || !valid || copy == null) return;
      if (state['event'] == null) {
        EventFormData? input;
        final week = DateTime.now().add(const Duration(days: 7));
        await showModalBottomSheet<void>(
          context: context,
          enableDrag: false,
          isDismissible: false,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => EventFormModal(
            enforceNoPastDates: true,
            initialData: EventFormData(
              activity: ride.cycle?.activity,
              name: ride.name,
              description: null,
              startDate: DateTime(week.year, week.month, week.day, 9),
              endDate: null,
            ),
            submitButtonText: 'Copier et créer le brouillon',
            onSubmit: (data) async {
              input = data;
              return true;
            },
          ),
        );
        if (input == null || !valid) return;
        try {
          await _transfer.create(input, copy: copy);
        } finally {
          if (valid) await _load();
        }
      } else {
        await _transfer.create(null, copy: copy);
        if (valid) await _load();
      }
      state = await _transfer.read();
    }
    if (!mounted || !valid || state['done'] != true) return;
    final repository = context.read<EventRepository>();
    if (creating) {
      // The form used here attaches every stage before opening the draft.
      // Refresh both home feeds without treating a refresh failure as an
      // invitation to submit a second copy.
      for (final feed in ['participating', 'future']) {
        unawaited(
          repository
              .refreshEvents(feed)
              .then<void>((_) {}, onError: (Object _) {}),
        );
      }
    }
    final details = await repository.fetchEventDetails(state['event']);
    if (!mounted || !valid) return;
    final router = context.router;
    await router.push(
      EventDetailsRoute(event: details.event.toMinimalEvent(), animate: false),
    );
  }

  Future<void> _fuel() async {
    if (ride.cycle != null) return;
    final path = ride.plan?.path;
    final along = path != null && path.length > 1;
    final stop = await FuelButton.open(
      context,
      startGuidance: running && along,
      track: along ? compute(prepareReplay, geometry(path)) : null,
      title: ride.name,
      along: along,
      privateGps: running ? library.personalPositions : null,
    );
    if (stop != null &&
        valid &&
        running &&
        !moving &&
        ride.plan?.path == path) {
      await _openGuidance(stop);
    }
  }

  Future<void> _radar() async {
    final path = ride.plan?.path;
    final age = DateTime.now().millisecondsSinceEpoch - (ride.lastFix ?? 0);
    final here = running && age >= -3000 && age < 12000
        ? ride.recentTrail.lastOrNull
        : null;
    await openRadar(
      context,
      title: ride.name,
      lines: path != null && path.length > 1
          ? [path]
          : sections(ride.path, ride.breaks),
      marker: here,
      focus: here == null && ride.path.length == 1 ? ride.path.first : null,
    );
  }

  Future<void> _openGuidance([FuelSelection? stop]) async {
    final plan = ride.plan;
    if (!running || plan == null) return;
    await openGuidance(
      context,
      title: ride.name,
      ride: ride,
      initialStop: stop,
      activity: ride.activity,
      kph: ride.cycle?.kph,
      track: compute(prepareReplay, plan.route),
      positions: library.personalPositions,
    );
    if (valid && ride.saved) await _load();
  }

  Future<void> _openRide() async {
    if (!running || (moving && ride.lastFix != null)) return;
    final plan = ride.plan;
    final page = ride.mode == SoloMode.free
        ? RideMode.free(ride: ride, library: library)
        : RideMode.personal(
            ride: ride,
            title: ride.name,
            route: plan!.route,
            fixes: library.personalPositions,
          );
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (valid && ride.saved) await _load();
  }

  Future<void> _guide() async {
    final point = ride.plan!.path.last;
    if (!await launchUrl(
      Uri.parse('google.navigation:q=${point[1]},${point[0]}&mode=d'),
      mode: LaunchMode.externalApplication,
    )) {
      if (!await launchUrl(
        Uri.https('www.google.com', '/maps/dir/', {
          'api': '1',
          'destination': '${point[1]},${point[0]}',
          'travelmode': 'driving',
        }),
        mode: LaunchMode.externalApplication,
      )) {
        throw const FormatException(
          'Aucune application de navigation disponible.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) {
      if (!valid) {
        return Scaffold(
          appBar: AppBar(title: const Text('Ma balade')),
          body: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: RideSpacing.gap,
                children: [
                  const Text('Cette balade n’est plus disponible.'),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: const Text('Retour'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (_openingMap) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      const actionGap = SizedBox(height: RideSpacing.gap);
      final c = Theme.of(context).colorScheme;
      final plan = ride.plan;
      final isRunning = running;
      final recordedTimes = _report?.times;
      final canTap = !_busy && !library.starting && !moving;
      final hasPlan = plan != null && plan.path.length >= 2;
      final stale = !ride.hasReliableFix(_now);
      final waiting = isRunning && ride.lastFix == null;
      final canMap = canTap || (waiting && !_busy && !library.starting);
      // Rebuild on expiry even when GPS callbacks stop entirely.
      _timer?.cancel();
      if (isRunning && !stale) {
        _timer = Timer(
          Duration(
            milliseconds: (ride.lastFix! + 10001 - _now).clamp(1, 12001),
          ),
          () {
            if (mounted && running) setState(() {});
          },
        );
      }
      final status = ride.saved
          ? 'Balade privée'
          : ride.full
          ? 'Journal plein'
          : !isRunning
          ? 'En pause'
          : stale
          ? 'Recherche du signal GPS'
          : 'GPS actif';
      return Scaffold(
        appBar: AppBar(
          title: Text(ride.saved ? 'Ma balade' : 'Balade personnelle'),
          actions: [
            IconButton(
              tooltip: 'Supprimer la balade',
              icon: const Icon(Icons.delete_outline),
              onPressed: canTap ? () => _run(_remove) : null,
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Text(
                DateFormat('EEE d MMM yyyy · HH:mm', 'fr_FR').format(ride.date),
                style: TextStyle(
                  color: c.secondary,
                  fontWeight: c.isClub ? FontWeight.w700 : null,
                ),
              ),
              const SizedBox(height: 6),
              Text(ride.name, style: Theme.of(context).textTheme.headlineSmall),
              if (ride.cycle != null) Text(ride.cycle!.summary),
              const SizedBox(height: 14),
              AbsorbPointer(
                absorbing: !canTap,
                child: SoloTrace(
                  path: plan?.path ?? const [],
                  recorded: _trace ?? ride.path,
                  replay: _report?.replay,
                  onReport: _report == null ? null : _showReport,
                  cycling: ride.cycle != null,
                  breaks: ride.breaks,
                  title: ride.name,
                ),
              ),
              const SizedBox(height: 14),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      c.isClub
                          ? c.secondaryContainer
                          : c.secondary.withValues(alpha: .14),
                      c.primaryContainer,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: c.secondary.withValues(alpha: .25)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        spacing: 8,
                        children: [
                          Icon(
                            ride.saved ? Icons.lock_outline : Icons.gps_fixed,
                            size: 18,
                            color: c.onSecondaryContainer,
                          ),
                          Expanded(
                            child: Text(
                              status,
                              style: TextStyle(
                                color: c.onSecondaryContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: c.isClub ? 16 : 24,
                        alignment: c.isClub
                            ? WrapAlignment.spaceBetween
                            : WrapAlignment.start,
                        runSpacing: 12,
                        children: [
                          _metric(
                            'Distance',
                            ride.meters < 1000
                                ? '${ride.meters} m'
                                : kilometers(ride.meters),
                            accent: c.isClub ? c.secondary : null,
                          ),
                          _metric('Durée', soloDuration(ride.seconds)),
                          if (isRunning)
                            _metric(
                              'Vitesse',
                              stale || ride.speed == null
                                  ? '—'
                                  : '${ride.speed!.round()} km/h',
                            ),
                          _metric('Dénivelé +', '${ride.ascent} m'),
                        ],
                      ),
                      if (recordedTimes != null && ride.breaks.isNotEmpty)
                        JournalTimeline(
                          compact: true,
                          gaps: [
                            for (final i in ride.breaks)
                              if (i > 0 && i < recordedTimes.length)
                                (recordedTimes[i - 1], recordedTimes[i]),
                          ],
                        ),
                      if (hasPlan) ...[
                        const Divider(height: 26),
                        Text('Itinéraire prévu · ${kilometers(plan.meters)}'),
                      ],
                      if (ride.saved) ...[
                        const SizedBox(height: 14),
                        if (_report != null)
                          FilledButton.icon(
                            icon: const Icon(Icons.insights_rounded),
                            label: Text(
                              ride.cycle == null ? 'Bilan moto' : 'Bilan vélo',
                            ),
                            onPressed: canTap ? _showReport : null,
                          )
                        else if (_loadingReport)
                          FilledButton.icon(
                            icon: const Icon(Icons.insights_rounded),
                            label: const Text('Calcul du bilan…'),
                            onPressed: null,
                          )
                        else ...[
                          Text(
                            _trace == null
                                ? 'Tracé GPS indisponible. Le résumé reste accessible.'
                                : 'Les mesures GPS sont insuffisantes pour le bilan détaillé.',
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Réessayer'),
                            onPressed: canTap ? () => _run(_load) : null,
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              if (ride.saved) PersonalSyncStatus(library: library, ride: ride),
              if (_busy && ModalRoute.isCurrentOf(context) == true)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: LinearProgressIndicator(),
                ),
              if (ride.full || ride.nearlyFull)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    ride.full
                        ? Recording.fullMessage
                        : 'Journal presque plein · ${Recording.maxPoints - ride.count} points restants. Enregistrez cette partie au prochain arrêt.',
                  ),
                ),
              if (_error != null ||
                  (!isRunning &&
                      !ride.saved &&
                      library.message != null &&
                      !ride.full))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _error ?? library.message!,
                    style: TextStyle(color: c.error),
                  ),
                ),
              const SizedBox(height: 16),
              if (moving && !waiting) ...[
                Text(
                  _unknown
                      ? 'Arrêt non confirmé · commandes verrouillées.'
                      : 'Commandes disponibles à l’arrêt.',
                  textAlign: TextAlign.center,
                ),
                if (_unknown)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.pause_rounded),
                    label: const Text('Je suis stationné · Mettre en pause'),
                    onPressed: _busy || library.starting
                        ? null
                        : _pauseWhenStopped,
                  ),
              ] else if (!ride.saved) ...[
                if (hasPlan && isRunning) ...[
                  FilledButton.icon(
                    icon: const Icon(Icons.navigation_rounded),
                    label: const Text('Guidage GPS'),
                    onPressed: canMap
                        ? () => _run(_openGuidance, launchMap: true)
                        : null,
                  ),
                  actionGap,
                  OutlinedButton.icon(
                    icon: const Icon(Icons.explore_rounded),
                    label: const Text('Suivre en mode Ride'),
                    onPressed: canMap ? _openRide : null,
                  ),
                  actionGap,
                ] else if (isRunning && ride.mode == SoloMode.free) ...[
                  FilledButton.icon(
                    icon: const Icon(Icons.navigation_rounded),
                    label: const Text('GPS en mode Ride'),
                    onPressed: canMap ? _openRide : null,
                  ),
                  actionGap,
                ],
                if (hasPlan &&
                    plan.mode == SoloMode.destination &&
                    ride.cycle == null) ...[
                  TextButton.icon(
                    icon: const Icon(Icons.navigation_outlined),
                    label: const Text('Ouvrir Google Maps'),
                    onPressed: canTap ? () => _run(_guide) : null,
                  ),
                  actionGap,
                ],
                if (!ride.full)
                  OutlinedButton.icon(
                    onPressed: isRunning
                        ? (canMap ? _pauseWhenStopped : null)
                        : canTap && library.active == null
                        ? () => _run(() => library.resumePersonal(ride))
                        : null,
                    icon: Icon(
                      isRunning
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    label: Text(
                      isRunning ? 'Mettre en pause' : 'Reprendre le GPS',
                    ),
                  ),
                actionGap,
                FilledButton.icon(
                  onPressed: canTap && ride.meters >= 10
                      ? () => _run(_finish)
                      : null,
                  icon: const Icon(Icons.flag_rounded),
                  label: const Text('Terminer la balade'),
                ),
                if (ride.meters < 10)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      'Le carnet est disponible après 10 m enregistrés.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  actionGap,
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: canTap ? () => _run(_radar) : null,
                      icon: const Icon(Icons.radar_rounded),
                      label: const Text('Radar météo'),
                    ),
                    if (ride.cycle != null)
                      TextButton.icon(
                        onPressed: canTap
                            ? () => openCyclePlaces(
                                context,
                                plan?.path ?? ride.path,
                                activity: ride.activity,
                                kph: ride.cycle!.kph,
                              )
                            : null,
                        icon: const Icon(Icons.water_drop_outlined),
                        label: const Text('Ravitaillement vélo'),
                      )
                    else
                      TextButton.icon(
                        onPressed: canTap ? () => _run(_fuel) : null,
                        icon: const Icon(Icons.local_gas_station_rounded),
                        label: const Text('Trouver une station'),
                      ),
                  ],
                ),
              ] else ...[
                OutlinedButton.icon(
                  onPressed: canTap && _trace != null
                      ? () => _run(
                          () => exportPersonalGpx(context, library, ride),
                        )
                      : null,
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('Exporter en GPX'),
                ),
                actionGap,
                if (library.session != null &&
                    library.personalOwner == ride.owner) ...[
                  OutlinedButton.icon(
                    onPressed: canTap
                        ? () => _run(
                            () => RiderEntry.open(
                              context,
                              owner: ride.owner,
                              journeyId: -ride.id,
                            ),
                          )
                        : null,
                    icon: const Icon(Icons.explore_outlined),
                    label: const Text('Découvertes et badges'),
                  ),
                  actionGap,
                ],
                OutlinedButton.icon(
                  onPressed: canTap && _trace != null
                      ? () => _run(_convert)
                      : null,
                  icon: const Icon(Icons.groups_rounded),
                  label: Text(
                    _linked
                        ? 'Ouvrir la sortie du club'
                        : _draft
                        ? 'Reprendre la création'
                        : 'Créer une sortie du club',
                    textAlign: TextAlign.center,
                  ),
                ),
                if (!_linked)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'Vous pourrez vérifier le brouillon avant publication.',
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
              const Divider(height: 24),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_location_alt_outlined),
                title: const Text('Ajouter une note de terrain'),
                subtitle: Text(
                  moving
                      ? 'Disponible à l’arrêt'
                      : 'Carnet de reconnaissance · privé',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: canTap && ride.count > 0
                    ? () => _run(_fieldJournal)
                    : null,
              ),
              const Divider(height: 32),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Photos',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Sur ce téléphone',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: canTap ? () => _run(_photo) : null,
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: const Text('Ajouter'),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final file in ride.photos)
                    GestureDetector(
                      onTap: canTap ? () => _view(file) : null,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          file,
                          frameBuilder: fadeImageFrame,
                          width: 88,
                          height: 88,
                          cacheWidth: 240,
                          fit: BoxFit.cover,
                          semanticLabel: 'Ouvrir la photo',
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _metric(String label, String value, {Color? accent}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 160),
        child: Text(
          value,
          key: ValueKey(value),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: accent,
            fontSize: 21,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    ],
  );
}
