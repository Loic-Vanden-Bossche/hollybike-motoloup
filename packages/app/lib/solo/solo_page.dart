import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/cycling/cycle_picker.dart';
import 'package:hollybike/cycling/cycle_gpx.dart';
import 'package:hollybike/cycling/cycle_routes.dart';
import 'package:hollybike/journey/roadbook/cycle_places.dart';
import 'package:hollybike/journey/loops/workshop.dart';
import 'package:hollybike/journey/loops/slots.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/journey/conditions/road_check_button.dart';
import 'package:hollybike/journey/navigation/departure_access.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:intl/intl.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/weather/widgets/radar_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'solo_destination.dart';
import 'solo_detail.dart';
import '../profile/rider/rider_screen.dart';
import 'solo_options.dart';
import 'solo_plan.dart';
import 'solo_ride.dart';
import 'solo_trace.dart';

/// Open only within the active session. Pop the entire personal stack if the
/// account changes, including any fullscreen photo or map on top of it.
Future<void> openPersonal(
  BuildContext context, {
  SoloRide? ride,
  bool history = false,
  SoloMode initialMode = SoloMode.free,
  LoopSeed? workshop,
}) async {
  final library = context.read<OfflineLibrary?>();
  if (library == null || library.closed || library.session == null) return;
  await library.initialized;
  if (!context.mounted || library.closed) return;
  final profiles = context.read<ProfileBloc>().profileRepository;
  var owner = profiles.profiles[library.session]?.id ?? library.personalOwner;
  final session = context.read<AuthBloc>().state.authSession;
  if (session == null || session.key != library.session) return;
  if (owner == null) {
    try {
      owner = (await profiles.getProfile(session)).id;
    } catch (_) {
      // A verified, previously downloaded event also identifies this account.
      owner = library.packs.values.firstOrNull?.owner;
    }
  }
  final available = owner != null && await library.bindProfile(owner);
  if (!context.mounted || library.closed) return;
  if (owner == null || !available || (ride != null && ride.owner != owner)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Profil ou stockage indisponible. Rouvrez votre profil puis réessayez.',
        ),
      ),
    );
    return;
  }
  final verifiedOwner = owner;
  final nav = Navigator.of(context);
  final origin = ModalRoute.of(context);
  final current = ride ?? (history ? null : library.personal);
  if (current != null && current.owner != owner) return;
  await nav.push<void>(
    MaterialPageRoute(
      builder: (_) => BlocListener<AuthBloc, AuthState>(
        listenWhen: (_, state) => state.authSession?.key != library.session,
        listener: (_, _) => nav.popUntil((r) => r == origin || r.isFirst),
        child: current == null
            ? SoloPage(
                library: library,
                owner: verifiedOwner,
                history: history,
                initialMode: initialMode,
                workshop: workshop,
              )
            : SoloDetail(library: library, ride: current),
      ),
    ),
  );
}

class SoloEntry extends StatelessWidget {
  const SoloEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<OfflineLibrary?>();
    if (library?.session == null) return const SizedBox.shrink();
    final current = library!.personal;

    final c = Theme.of(context).colorScheme;
    final active = current != null && library.active == current.journal;
    final title = current == null
        ? 'Partir rouler'
        : active
        ? 'Balade en cours'
        : current.full
        ? 'Enregistrer ma balade'
        : 'Reprendre ma balade';
    final subtitle = current == null
        ? 'Balade personnelle'
        : '${kilometers(current.meters)} · ${current.full
              ? 'Journal plein'
              : active
              ? 'GPS actif'
              : 'En pause'}';
    return RideAction(
      label: title,
      detail: Text(subtitle),
      icon: active ? Icons.gps_fixed_rounded : Icons.two_wheeler_rounded,
      onTap: () => openPersonal(context),
      trailing: library.hasPersonalHistory
          ? IconButton(
              tooltip: 'Mes balades privées',
              icon: Icon(Icons.history_rounded, color: c.secondary),
              onPressed: () => openPersonal(context, history: true),
            )
          : null,
    );
  }
}

class SoloPage extends StatefulWidget {
  final OfflineLibrary library;
  final int owner;
  final bool history;
  final SoloMode initialMode;
  final LoopSeed? workshop;
  const SoloPage({
    super.key,
    required this.library,
    required this.owner,
    this.history = false,
    this.workshop,
    this.initialMode = SoloMode.free,
  });
  @override
  State<SoloPage> createState() => _SoloPageState();
}

class _SoloPageState extends State<SoloPage> {
  late SoloMode _mode = widget.initialMode;
  final _scroll = ScrollController();
  List<SoloPlan> _loops = const [];
  bool _restoredLoop = false;
  bool _editingLoop = false;
  (String, Point)? _destination;
  var _options = const SoloRouteOptions();
  SoloPlan? _plan;
  late CycleProfile? _cycle = widget.workshop?.cycle;
  SoloPlan? _savedGpx;
  List<SoloPlan> _alternatives = const [];
  String? _progress;
  int _cycleKm = 30;
  bool _previewing = false;
  int _km = 80, _variant = 0;
  bool _busy = false, _launching = false;
  String? _error;
  late bool _history = widget.history;

  Future<void> _showHistory() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (page) => Scaffold(
        appBar: AppBar(title: const Text('Mes balades')),
        body: SafeArea(
          child: RiderScreen.history(
            owner: widget.owner,
            library: library,
            onOpen: _openRide,
          ),
        ),
      ),
    ),
  );
  RoadbookService? _service;
  int _request = 0;
  OfflineLibrary get library => widget.library;

  @override
  void initState() {
    super.initState();
    if (widget.workshop != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !library.closed) _workshop(widget.workshop);
      });
    }
    final session = library.session;
    if (session != null) {
      PrivateGpx(library.directory).saved().then((p) {
        if (p != null && mounted && !library.closed) {
          setState(() => _savedGpx = p);
        }
      });
    }
  }

  Future<void> _profile({bool motor = false}) async {
    final session = library.session;
    if (session == null || _busy) return;
    final old = _plan;
    if (old != null &&
        old.mode != SoloMode.gpx &&
        await showGlassConfirmationDialog(
              context: context,
              title: 'Changer de pratique ou de vélo ?',
              message: 'Le parcours calculé devra être recalculé avec le nouveau profil.',
              confirmLabel: 'Continuer',
            ) !=
            true) {
      return;
    }
    if (!mounted || library.closed) return;
    final p = motor
        ? null
        : await chooseCycle(context, session, current: _cycle);
    if (!mounted || library.closed || !motor && p == null) return;
    final destination = _destination;
    _reset(_mode == SoloMode.gpx && motor ? SoloMode.free : _mode);
    setState(() {
      _cycle = p;
      _destination = destination;
      if (old != null && old.mode == SoloMode.gpx && p != null) {
        _plan = SoloPlan.read({
          ...old.toJson(),
          'cycle': p.toJson(),
          'seconds': (old.meters * 3.6 / p.kph).round(),
        });
      }
    });
  }

  Future<void> _import() async {
    if (_cycle == null) await _profile();
    final cycle = _cycle;
    if (cycle == null || !mounted || library.closed) return;
    await _execute((id) async {
      final result = await importCycleGpx(context, cycle);
      if (result == null || !_valid(id)) return;
      _useGpx(result);
    });
  }

  void _useGpx(SoloPlan plan) {
    setState(() {
      _cycle = plan.cycle;
      _mode = SoloMode.gpx;
      _destination = null;
      _plan = plan;
      _alternatives = const [];
      _previewing = false;
      _error = null;
    });
    _showPreview();
  }

  Widget _practice(BuildContext context) {
    final cycle = _cycle;
    final plan = _plan;
    final saved = _savedGpx;
    return Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Moto'),
                  selected: cycle == null,
                  onSelected: _busy
                      ? null
                      : (selected) {
                          if (selected) _profile(motor: true);
                        },
                ),
                ChoiceChip(
                  label: const Text('Vélo'),
                  selected: cycle != null,
                  onSelected: _busy ? null : (_) => _profile(),
                ),
              ],
            ),
            TextButton.icon(
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('Importer un GPX'),
              onPressed: _busy ? null : _import,
            ),
          ],
        ),
        if (cycle != null)
          AbsorbPointer(
            absorbing: _busy,
            child: RideActions(
              children: [
                RideAction(
                  icon: Icons.directions_bike_outlined,
                  label: 'Choisir mon vélo',
                  detail: Text(cycle.summary),
                  onTap: () => _profile(),
                ),
              ],
            ),
          ),
        if (saved != null)
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: _busy ? null : () => _useGpx(saved),
                  child: Text('Reprendre le GPX · ${kilometers(saved.meters)}'),
                ),
              ),
              IconButton(
                tooltip: 'Retirer le GPX privé',
                icon: const Icon(Icons.delete_outline),
                onPressed: _busy
                    ? null
                    : () => _execute((id) async {
                        await PrivateGpx(library.directory).remove();
                        if (_valid(id)) setState(() => _savedGpx = null);
                      }),
              ),
            ],
          ),
        if (cycle != null && plan != null) ...[
          CycleRoutes(
            choices: _alternatives,
            selected: plan,
            onSelect: (p) => setState(() {
              _plan = p;
              _previewing = false;
            }),
            onPreview: (v) => setState(() => _previewing = v),
          ),
          if (plan.mode == SoloMode.gpx && saved != plan)
            OutlinedButton.icon(
              icon: const Icon(Icons.download_for_offline_outlined),
              label: Text(
                saved == null
                    ? 'Garder le GPX hors connexion'
                    : 'Remplacer le GPX hors connexion',
              ),
              onPressed: _busy
                  ? null
                  : () => _execute((id) async {
                      await PrivateGpx(library.directory).save(plan);
                      if (_valid(id)) setState(() => _savedGpx = plan);
                    }),
            ),
        ],
        if (cycle != null && cycle.electric)
          CycleRangeCard(
            profile: cycle,
            distanceKm: (plan?.meters ?? 0) / 1000,
            climb: plan == null ? 0 : (cycleGain(plan) ?? 0).toDouble(),
            onEdit: _busy ? null : () => _profile(),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _request++;
    _service?.close();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _execute(Future<void> Function(int) run) async {
    if (_busy || library.closed) return;
    final id = ++_request;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await run(id);
    } catch (e) {
      if (_valid(id)) {
        _error = e is FormatException
            ? e.message
            : e is TimeoutException
            ? 'Délai dépassé. Réessayez à ciel ouvert ou partez en mode libre.'
            : 'Impossible de préparer le trajet. Vérifiez le réseau et le GPS.';
      }
    } finally {
      if (_valid(id)) {
        setState(() {
          _busy = false;
          _launching = false;
          _progress = null;
        });
      }
    }
  }

  bool _valid(int id) => mounted && !library.closed && _request == id;

  void _reset(SoloMode mode) {
    if (_launching) return;
    _request++;
    _service?.close();
    _service = null;
    _destination = null;
    _restoredLoop = false;
    setState(() {
      _busy = false;
      _mode = mode;
      _progress = null;
      _error = null;
      _plan = null;
      _alternatives = const [];
      _previewing = false;
    });
  }

  void _showPreview() {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _restoreLoop(SoloPlan plan) {
    setState(() {
      _plan = plan;
      _km = plan.targetKm!;
      _restoredLoop = true;
      _editingLoop = false;
      _error = null;
    });
    _showPreview();
  }

  Future<void> _workshop([LoopSeed? seed]) async {
    if (_busy || library.closed) return;
    final result = await Navigator.push<SoloPlan>(
      context,
      MaterialPageRoute(
        builder: (_) => LoopWorkshop(
          seed: seed ?? LoopSeed(cycle: _cycle),
          library: library,
          owner: widget.owner,
        ),
      ),
    );
    if (result == null || !mounted || library.closed) return;
    _reset(SoloMode.loop);
    setState(() {
      _cycle = result.cycle;
      _plan = result;
      _editingLoop = false;
      _alternatives = result.cycle == null ? const [] : [result];
    });
    _showPreview();
  }

  Future<void> _calculate(int id) async {
    final destination = _destination;
    final client = context.read<DioClient>();
    if (!await ensureRideAccess(context) || !_valid(id)) return;
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    if (!_valid(id)) return;
    final start = [p.longitude, p.latitude];
    final service = _service ??= RoadbookService(
      client,
      library.session!,
      0,
      null,
    );
    final planner = SoloPlanner(
      service.route,
      (centers) => library.api('/fuel/stations', {'centers': centers}),
    );
    if (_cycle case final cycle?) {
      final loop = destination == null;
      final results = await cycleRoutes(
        service.route,
        cycle,
        loop ? cycleLoop(start, _cycleKm, _variant++) : [start, destination.$2],
        loop ? 'Boucle vélo' : destination.$1,
        targetKm: loop ? _cycleKm : null,
        active: () => _valid(id),
        progress: (text) {
          if (_valid(id)) setState(() => _progress = text);
        },
      );
      if (!_valid(id)) return;
      _alternatives = results;
      _plan = results.first;
      _previewing = false;
      _showPreview();
      return;
    }
    final next = destination == null
        ? await planner.loop(start, _km, _variant++)
        : await planner.destination(
            start,
            destination.$2,
            destination.$1,
            options: _options,
          );
    if (!_valid(id)) return;
    // Only successful calculations evict a variant. Selecting an older one
    // restores its original target, route and preview without a network call.
    if (next.mode == SoloMode.loop) _loops = [next, ..._loops.take(2)];
    _restoredLoop = false;
    _editingLoop = false;
    _plan = next;
    _showPreview();
  }

  Future<void> _launch(int id, {required bool withMap}) async {
    if (_mode != SoloMode.free && _plan == null || _previewing) return;
    _launching = true;
    if (!await ensureRideAccess(context, recording: true) || !_valid(id)) {
      return;
    }
    if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
    if (library.personal != null ||
        library.active != null ||
        library.starting) {
      return;
    }
    final plan = _plan ?? SoloPlan.free(cycle: _cycle);
    final name = plan.mode == SoloMode.free
        ? 'Balade du ${DateFormat('d MMMM', 'fr_FR').format(DateTime.now())}'
        : plan.title;
    await library.startPersonal(widget.owner, plan, name);
    if (!_valid(id)) return;
    final ride = library.personal;
    if (ride == null ||
        library.active != ride.journal ||
        ride.owner != widget.owner) {
      throw FormatException(
        library.message ?? 'Un autre enregistrement est en cours.',
      );
    }
    if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
    final nav = Navigator.of(context);
    await nav.push<void>(
      MaterialPageRoute(
        builder: (_) =>
            SoloDetail(library: library, ride: ride, startInMap: withMap),
      ),
    );
    if (mounted &&
        _valid(id) &&
        ModalRoute.isCurrentOf(context) == true &&
        nav.canPop()) {
      nav.pop();
    }
  }

  Future<void> _openRide(SoloRide ride) async {
    if (library.closed ||
        ride.owner != widget.owner ||
        !library.soloRides.contains(ride)) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SoloDetail(library: library, ride: ride),
      ),
    );
    // Photo edits in SoloDetail are local to the ride.
    if (mounted && !library.closed) setState(() {});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) {
      final theme = Theme.of(context), c = theme.colorScheme;
      final history = library.soloRides.where((r) => r.owner == widget.owner);
      final blocked =
          _previewing ||
          library.active != null ||
          library.personal != null ||
          library.starting;
      final plan = _plan;
      final destination = _destination;
      final free = _mode == SoloMode.free;
      final size = MediaQuery.sizeOf(context);
      final gutter = size.width > 672 ? (size.width - 640) / 2 : 16.0;
      // Leave space for the actual controls on short screens and at large
      // font sizes. A calculated route is always shown, in any orientation.
      final showLandscape =
          _cycle == null &&
          plan == null &&
          size.height >= 660 &&
          size.height >= size.width &&
          MediaQuery.textScalerOf(context).scale(14) <= 18;
      // When the privacy notice fills the viewport, put the choices first.
      // Keep the full notice before the action that starts recording.
      final modesFirst =
          size.height < 500 ||
          size.width < MediaQuery.textScalerOf(context).scale(240);
      final modes = AbsorbPointer(
        absorbing: _launching,
        child: _Modes(value: _mode, cycling: _cycle != null, select: _reset),
      );
      final compact =
          _cycle == null &&
          plan != null &&
          plan.mode == SoloMode.loop &&
          !_editingLoop;
      final pinActions =
          compact && !_history && MediaQuery.sizeOf(context).height >= 520;
      final actions = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (compact)
            const Text(
              'Sauvegarde privée · Position non partagée avec le club.',
            ),
          if (blocked)
            Text(
              _previewing
                  ? 'Retenez le parcours affiché avant de partir.'
                  : 'Terminez le suivi en cours avant de repartir.',
            ),
          FilledButton.icon(
            onPressed: _busy || blocked
                ? null
                : () => _execute((id) => _launch(id, withMap: true)),
            icon: Icon(free ? Icons.explore_rounded : Icons.navigation_rounded),
            label: Text(
              free
                  ? 'Rouler en mode Ride'
                  : _mode == SoloMode.gpx
                  ? 'Suivre le tracé'
                  : 'Démarrer avec guidage',
              textAlign: TextAlign.center,
            ),
          ),
          OutlinedButton.icon(
            onPressed: _busy || blocked
                ? null
                : () => _execute((id) => _launch(id, withMap: false)),
            icon: const Icon(Icons.gps_fixed_rounded),
            label: const Text(
              'Enregistrer uniquement',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
      return Scaffold(
        appBar: AppBar(
          title: Text(_history ? 'Mes balades' : 'Partir rouler'),
          actions: [
            if (!_history &&
                (history.isNotEmpty || library.privateSync != null))
              IconButton(
                tooltip: 'Mes balades privées',
                icon: const Icon(Icons.history_rounded),
                onPressed: _busy ? null : _showHistory,
              ),
          ],
        ),
        bottomNavigationBar: pinActions
            ? SafeArea(
                top: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .45,
                  ),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 12),
                    child: actions,
                  ),
                ),
              )
            : null,
        body: SafeArea(
          child: _history
              ? RiderScreen.history(
                  key: ValueKey((library.session, widget.owner)),
                  owner: widget.owner,
                  library: library,
                  onOpen: _openRide,
                  onCreate: library.personal == null
                      ? () => setState(() => _history = false)
                      : null,
                )
              : ListView(
                  controller: _scroll,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 24),
                  children: [
                    if (library.session != null) ...[
                      _practice(context),
                      const SizedBox(height: 12),
                    ],
                    if (showLandscape)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: HomeLandscape(
                          now: DateTime.now(),
                          sky: Sky.clear,
                        ),
                      )
                    else if (_cycle == null && plan != null)
                      SoloTrace(
                        path: plan.path,
                        cacheOnly: _restoredLoop,
                        recorded: const [],
                        title: plan.title,
                      ),
                    if (compact) ...[
                      const SizedBox(height: 10),
                      Text(
                        '${kilometers(plan.meters)} · ${soloDuration(plan.seconds)}',
                        style: theme.textTheme.titleLarge,
                      ),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          if (plan.via case final via?) Text('Via $via'),
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => setState(() => _editingLoop = true),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Modifier'),
                          ),
                        ],
                      ),
                    ] else ...[
                      if (showLandscape || _cycle == null && plan != null)
                        const SizedBox(height: 16),
                      if (modesFirst) ...[modes, const SizedBox(height: 16)],
                      Semantics(
                        header: true,
                        child: Row(
                          spacing: 8,
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              color: c.secondary,
                              size: 20,
                            ),
                            Expanded(
                              child: Text(
                                'Balade personnelle',
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tracé sauvegardé sur votre compte privé à l’arrivée. Le club ne voit pas votre position. Les photos restent sur ce téléphone.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: c.onPrimaryContainer,
                        ),
                      ),
                      if (!modesFirst) ...[const SizedBox(height: 16), modes],
                    ],
                    const SizedBox(height: 18),
                    ContentReveal(
                      // Rotation can remove the landscape above the address.
                      key: const ValueKey('personal-route-options'),
                      revision: (_mode, plan),
                      resize: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (free)
                            const Text(
                              'Sans itinéraire imposé, même hors connexion.',
                            ),
                          if (_cycle != null &&
                              (_mode == SoloMode.destination ||
                                  _mode == SoloMode.loop))
                            const Text(
                              'Le serveur transmet votre départ, les points de passage et l’arrivée au moteur vélo BRouter pour calculer les variantes.',
                            ),
                          if (_mode == SoloMode.destination) ...[
                            if (destination != null) ...[
                              Text(
                                destination.$1,
                                style: theme.textTheme.titleMedium,
                              ),
                              if (plan != null)
                                Text(
                                  '${kilometers(plan.meters)} · ${soloDuration(plan.seconds)} estimées',
                                ),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: _busy ? null : () => _reset(_mode),
                                  child: const Text('Changer de destination'),
                                ),
                              ),
                            ],
                            if (_cycle == null)
                              SoloRouteSettings(
                                options: _options,
                                onChanged: _busy
                                    ? null
                                    : (options) => setState(() {
                                        _options = options;
                                        _plan = null;
                                        _error = null;
                                      }),
                              ),
                            const SizedBox(height: 12),
                            if (destination == null)
                              SoloPlaceSearch(
                                enabled: !_busy,
                                onSelect: (place) {
                                  _destination = place;
                                  _execute(_calculate);
                                },
                              )
                            else if (plan == null)
                              FilledButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _execute(_calculate),
                                icon: const Icon(Icons.route_rounded),
                                label: Text(
                                  _cycle == null
                                      ? 'Calculer le trajet'
                                      : 'Calculer à vélo',
                                ),
                              ),
                          ],
                          if (_mode == SoloMode.loop &&
                              !compact &&
                              library.session != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : _workshop,
                                icon: const Icon(Icons.more_time_rounded),
                                label: const Text('Rentrer avant'),
                              ),
                            ),
                          if (_mode == SoloMode.loop && _cycle != null) ...[
                            Text('Environ $_cycleKm km'),
                            Slider(
                              semanticFormatterCallback: (v) =>
                                  '${v.round()} km',
                              value: _cycleKm.toDouble(),
                              min: 5,
                              max: 120,
                              divisions: 23,
                              label: '$_cycleKm km',
                              onChanged: _busy
                                  ? null
                                  : (v) => setState(() {
                                      _cycleKm = v.round();
                                      _plan = null;
                                      _previewing = false;
                                    }),
                            ),
                          ],
                          if (_mode == SoloMode.loop &&
                              !compact &&
                              _cycle == null) ...[
                            if (plan == null) ...[
                              Text(
                                'Environ $_km km',
                                style: theme.textTheme.titleMedium,
                              ),
                              Slider(
                                semanticFormatterCallback: (v) =>
                                    '${v.round()} km',
                                activeColor: c.secondary,
                                inactiveColor: c.outlineVariant,
                                value: _km.toDouble(),
                                min: 30,
                                max: 180,
                                divisions: 15,
                                label: '$_km km',
                                onChanged: _busy
                                    ? null
                                    : (v) => setState(() => _km = v.round()),
                              ),
                              const Text(
                                'Retour au départ par des routes sinueuses, sans péage ni autoroute.',
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (_loops.isNotEmpty)
                              SoloLoopChoices(
                                plans: _loops,
                                selected: plan,
                                onSelect: _busy ? null : _restoreLoop,
                              ),
                          ],
                          if (_mode == SoloMode.loop && !compact) ...[
                            if (plan == null)
                              FilledButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _execute(_calculate),
                                icon: const Icon(Icons.alt_route_rounded),
                                label: Text(
                                  _cycle == null
                                      ? 'Proposer une boucle'
                                      : 'Calculer à vélo',
                                ),
                              )
                            else
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _execute(_calculate),
                                icon: const Icon(Icons.alt_route_rounded),
                                label: const Text('Autre boucle'),
                              ),
                            if (plan != null && _cycle == null) ...[
                              TextButton(
                                onPressed: _busy ? null : () => _reset(_mode),
                                child: const Text('Changer la distance'),
                              ),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () {
                                        setState(() => _editingLoop = false);
                                        _showPreview();
                                      },
                                child: const Text('Garder cette boucle'),
                              ),
                            ],
                          ],
                          if (!free && !compact && _cycle == null)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                _mode == SoloMode.loop
                                    ? 'Le calcul en ligne utilise votre position et les points de passage.'
                                    : 'Recherche IGN en France. Le calcul en ligne utilise votre position et la destination.',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                _error!,
                                style: TextStyle(color: c.error),
                              ),
                            ),
                          if (_progress != null) Text(_progress!),
                          if (_busy && ModalRoute.isCurrentOf(context) == true)
                            const Padding(
                              padding: EdgeInsets.only(top: 14),
                              child: LinearProgressIndicator(),
                            ),
                          if (free || plan != null) ...[
                            const SizedBox(height: 12),
                            if (!pinActions) ...[
                              actions,
                              const SizedBox(height: 16),
                            ],
                            AbsorbPointer(
                              absorbing: _busy,
                              child: RideActions(
                                children: [
                                  const DepartureAudioCheck(),
                                  if (plan != null &&
                                      plan.seconds > 0 &&
                                      library.session != null)
                                    RideAction(
                                      icon: Icons.schedule_rounded,
                                      label: 'Comparer les créneaux',
                                      onTap: () => openSlots(
                                        context,
                                        library,
                                        [SlotRoute.fromPlan(plan)],
                                        DateTime.fromMillisecondsSinceEpoch(
                                          plan.analysis?['departure'] ??
                                              DateTime.now()
                                                  .millisecondsSinceEpoch,
                                        ),
                                      ),
                                    ),
                                  if (plan != null && _cycle == null)
                                    RoadCheckButton.personal(plan),
                                  if (plan != null && _cycle != null)
                                    RideAction(
                                      icon: Icons.water_drop_outlined,
                                      label: 'Ravitaillement vélo',
                                      onTap: () => openCyclePlaces(
                                        context,
                                        plan.path,
                                        activity: plan.activity,
                                        kph: _cycle!.kph,
                                      ),
                                    ),
                                  RideAction(
                                    icon: Icons.radar_rounded,
                                    label: 'Radar des précipitations',
                                    detail: const Text(
                                      'Pluie et neige observées · RainViewer',
                                    ),
                                    onTap: () => openRadar(
                                      context,
                                      title: plan?.title ?? 'Balade libre',
                                      lines: [if (plan != null) plan.path],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      );
    },
  );
}

class _Modes extends StatelessWidget {
  final SoloMode value;
  final ValueChanged<SoloMode> select;
  final bool cycling;
  const _Modes({
    required this.value,
    required this.cycling,
    required this.select,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(13) * 21;
        Widget option(SoloMode mode, IconData icon, String label) {
          final selected = value == mode;
          final highlighted = c.isClub && selected;
          final color = highlighted
              ? c.onSecondary
              : selected
              ? c.secondary
              : c.onSurfaceVariant;
          final text = Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: color,
              fontSize: 13,
            ),
          );
          final glyph = Icon(
            icon,
            size: 22,
            color: c.isClub && !selected ? c.secondary : color,
          );
          final content = Padding(
            padding: EdgeInsets.symmetric(
              horizontal: c.isClub && stacked ? 24 : 6,
              vertical: 12,
            ),
            child: stacked
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 10,
                    children: [
                      glyph,
                      Flexible(child: text),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [glyph, text],
                  ),
          );
          return Semantics(
            selected: selected,
            button: true,
            inMutuallyExclusiveGroup: true,
            child: Material(
              color: highlighted
                  ? c.secondary
                  : selected
                  ? c.secondaryContainer
                  : c.primaryContainer,
              animationDuration:
                  c.isClub || MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: selected
                      ? c.secondary.withValues(alpha: .65)
                      : c.isClub
                      ? c.outlineVariant
                      : c.outlineVariant.withValues(alpha: .38),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  if (!selected) select(mode);
                },
                child: highlighted
                    ? Stack(
                        alignment: Alignment.center,
                        children: [
                          content,
                          PositionedDirectional(
                            top: 6,
                            end: 6,
                            child: Icon(
                              Icons.check_circle_rounded,
                              color: color,
                              size: 15,
                            ),
                          ),
                        ],
                      )
                    : content,
              ),
            ),
          );
        }

        final options = [
          option(
            SoloMode.free,
            cycling ? Icons.directions_bike_rounded : Icons.two_wheeler_rounded,
            'Libre',
          ),
          option(SoloMode.destination, Icons.near_me_rounded, 'Destination'),
          option(SoloMode.loop, Icons.loop_rounded, 'Boucle'),
        ];
        return stacked
            ? Column(spacing: 8, children: options)
            : Row(
                spacing: 8,
                children: [
                  for (var i = 0; i < options.length; i++)
                    Expanded(flex: i == 1 ? 4 : 3, child: options[i]),
                ],
              );
      },
    );
  }
}
