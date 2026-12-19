import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/journey/conditions/road_check_button.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'solo_detail.dart';
import 'solo_plan.dart';
import 'solo_ride.dart';
import 'solo_trace.dart';

/// Open only within the active session. Pop the entire personal stack if the
/// account changes, including any fullscreen photo or map on top of it.
Future<void> openPersonal(
  BuildContext context, {
  SoloRide? ride,
  bool history = false,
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
            ? SoloPage(library: library, owner: verifiedOwner, history: history)
            : SoloDetail(library: library, ride: current),
      ),
    ),
  );
}

class SoloEntry extends StatelessWidget {
  final bool compact;
  const SoloEntry({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<OfflineLibrary?>();
    if (library?.session == null) return const SizedBox.shrink();
    final current = library!.personal;
    if (!compact && current != null) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final active = current != null && library.active == current.journal;
    final title = current == null
        ? 'Partir rouler'
        : active
        ? 'Balade en cours'
        : 'Reprendre ma balade';
    final subtitle = current == null
        ? 'Balade personnelle'
        : '${kilometers(current.meters)} · ${active ? 'GPS actif' : 'En pause'}';
    return Material(
      color: c.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(compact ? 24 : 20),
        side: BorderSide(color: c.secondary.withValues(alpha: .28)),
      ),
      child: InkWell(
        onTap: () => openPersonal(context),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: compact ? 10 : 12,
          ),
          child: Row(
            spacing: 12,
            children: [
              CircleAvatar(
                radius: compact ? 16 : 21,
                backgroundColor: c.secondary.withValues(alpha: .14),
                foregroundColor: c.secondary,
                child: Icon(
                  active ? Icons.gps_fixed_rounded : Icons.two_wheeler_rounded,
                  size: compact ? 19 : 24,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: compact ? 14 : 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!compact)
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: c.onPrimary.withValues(alpha: .76),
                        ),
                      ),
                  ],
                ),
              ),
              if (library.soloRides.any((r) => r.saved))
                IconButton(
                  tooltip: 'Mes balades privées',
                  icon: Icon(Icons.history_rounded, color: c.secondary),
                  onPressed: () => openPersonal(context, history: true),
                )
              else
                Icon(Icons.chevron_right_rounded, color: c.secondary),
            ],
          ),
        ),
      ),
    );
  }
}

class SoloPage extends StatefulWidget {
  final OfflineLibrary library;
  final int owner;
  final bool history;
  const SoloPage({
    super.key,
    required this.library,
    required this.owner,
    this.history = false,
  });
  @override
  State<SoloPage> createState() => _SoloPageState();
}

class _SoloPageState extends State<SoloPage> {
  SoloMode _mode = SoloMode.free;
  SoloPlan? _plan;
  int _km = 80, _variant = 0;
  bool _busy = false;
  String? _error;
  late bool _history = widget.history;
  final _query = TextEditingController();
  final _places = <(String, Point)>[];
  final _http = http.Client();
  RoadbookService? _service;
  int _request = 0;
  OfflineLibrary get library => widget.library;

  @override
  void dispose() {
    _request++;
    _http.close();
    _service?.close();
    _query.dispose();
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
      if (_valid(id)) setState(() => _busy = false);
    }
  }

  bool _valid(int id) => mounted && !library.closed && _request == id;

  void _reset(SoloMode mode) {
    _request++;
    _service?.close();
    _service = null;
    setState(() {
      _busy = false;
      _mode = mode;
      _error = null;
      _places.clear();
      _plan = null;
    });
  }

  Future<void> _search(int id) async {
    final search = _query.text.trim();
    if (search.length < 3) {
      throw const FormatException('Saisissez au moins trois caractères.');
    }
    FocusScope.of(context).unfocus();
    _places.clear();
    final response = await _http
        .get(
          Uri.https('data.geopf.fr', '/geocodage/search', {
            'q': search,
            'index': 'address,poi',
            'limit': '6',
          }),
        )
        .timeout(const Duration(seconds: 10));
    if (!_valid(id)) return;
    if (response.statusCode != 200) {
      throw const FormatException('Recherche indisponible pour le moment.');
    }
    final results = jsonDecode(utf8.decode(response.bodyBytes));
    for (final item in results['features']) {
      final props = item['properties'];
      final label = (props['label'] ?? props['toponym'] ?? props['name'])
          ?.toString()
          .trim();
      final point = coordinates(item['geometry']?['coordinates']);
      if (label != null && label.isNotEmpty && point != null) {
        _places.add((label, point));
      }
    }
    if (_places.isEmpty) {
      throw const FormatException(
        'Aucun lieu trouvé en France. Précisez la ville.',
      );
    }
  }

  Future<void> _calculate(int id, [(String, Point)? destination]) async {
    final client = context.read<DioClient>();
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const FormatException('Activez le GPS pour calculer le départ.');
    }
    if (!_valid(id)) return;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && _valid(id)) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      throw const FormatException(
        'Autorisez la localisation dans les réglages pour préparer le départ.',
      );
    }
    if (!_valid(id)) return;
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
    final next = destination == null
        ? await planner.loop(start, _km, _variant++)
        : await planner.destination(start, destination.$2, destination.$1);
    if (_valid(id)) {
      _plan = next;
      _places.clear();
    }
  }

  Future<void> _launch(int id) async {
    final plan = _plan ?? const SoloPlan.free();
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
    if (!mounted) return;
    final nav = Navigator.of(context);
    await nav.push<void>(
      MaterialPageRoute(
        builder: (_) => SoloDetail(library: library, ride: ride),
      ),
    );
    if (_valid(id) && nav.canPop()) nav.pop();
  }

  Widget _resize({required Widget child}) =>
      MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(
          duration: const Duration(milliseconds: 220),
          alignment: Alignment.topCenter,
          curve: Curves.easeOutCubic,
          child: child,
        );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) {
      final theme = Theme.of(context), c = theme.colorScheme;
      final history = library.soloRides.where((r) => r.owner == widget.owner);
      final blocked =
          library.active != null ||
          library.personal != null ||
          library.starting;
      final plan = _plan;
      return Scaffold(
        appBar: AppBar(
          title: Text(_history ? 'Mes balades' : 'Partir rouler'),
          actions: [
            if (!_history && history.isNotEmpty)
              IconButton(
                tooltip: 'Mes balades privées',
                icon: const Icon(Icons.history_rounded),
                onPressed: () => setState(() => _history = true),
              ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: _history
                ? [
                    const Text('Carnet privé · Sur ce téléphone'),
                    const SizedBox(height: 12),
                    for (final r in history)
                      Card(
                        child: ListTile(
                          leading: Icon(
                            r.saved ? Icons.route_rounded : Icons.gps_fixed,
                            color: c.secondary,
                          ),
                          title: Text(r.name),
                          subtitle: Text(
                            '${DateFormat('d MMM yyyy', 'fr_FR').format(r.date)} · ${r.saved ? kilometers(r.meters) : 'À reprendre'}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  SoloDetail(library: library, ride: r),
                            ),
                          ),
                        ),
                      ),
                    if (library.personal == null)
                      TextButton.icon(
                        onPressed: () => setState(() => _history = false),
                        icon: const Icon(Icons.add_road_rounded),
                        label: const Text('Nouvelle balade'),
                      ),
                  ]
                : [
                    if (plan == null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: HomeLandscape(
                          now: DateTime.now(),
                          sky: Sky.clear,
                        ),
                      )
                    else
                      SoloTrace(
                        path: plan.path,
                        recorded: const [],
                        title: plan.title,
                      ),
                    const SizedBox(height: 20),
                    Text(
                      'Balade personnelle',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'Votre tracé et vos photos restent sur ce téléphone. Aucun partage automatique avec le club.',
                    ),
                    const SizedBox(height: 18),
                    _Modes(value: _mode, select: _reset),
                    const SizedBox(height: 18),
                    _resize(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_mode == SoloMode.free)
                            const Text(
                              'Roulez à votre rythme, sans itinéraire imposé. Le GPS fonctionne aussi sans réseau.',
                            ),
                          if (_mode == SoloMode.destination &&
                              plan == null) ...[
                            TextField(
                              controller: _query,
                              enabled: !_busy,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (_) => _execute(_search),
                              onChanged: (_) => setState(() => _places.clear()),
                              decoration: InputDecoration(
                                labelText: 'Ville, adresse ou lieu en France',
                                suffixIcon: IconButton(
                                  tooltip: 'Rechercher',
                                  icon: const Icon(Icons.search),
                                  onPressed: _busy
                                      ? null
                                      : () => _execute(_search),
                                ),
                              ),
                            ),
                            for (final place in _places)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(place.$1),
                                trailing: const Icon(
                                  Icons.arrow_forward_rounded,
                                ),
                                onTap: _busy
                                    ? null
                                    : () => _execute(
                                        (id) => _calculate(id, place),
                                      ),
                              ),
                          ],
                          if (_mode == SoloMode.loop && plan == null) ...[
                            Text(
                              'Environ $_km km',
                              style: theme.textTheme.titleMedium,
                            ),
                            Slider(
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
                              'Routes sinueuses avec retour au départ, en évitant les péages et autoroutes.',
                            ),
                          ],
                          if (plan != null) ...[
                            Text(
                              plan.title,
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              '${kilometers(plan.meters)} · ${soloDuration(plan.seconds)} estimées',
                            ),
                            const SizedBox(height: 12),
                            RoadCheckButton.personal(plan),
                            TextButton(
                              onPressed: _busy ? null : () => _reset(_mode),
                              child: Text(
                                _mode == SoloMode.loop
                                    ? 'Changer la distance'
                                    : 'Changer de destination',
                              ),
                            ),
                          ],
                          if (_mode != SoloMode.free)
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
                          if (_busy && ModalRoute.isCurrentOf(context) == true)
                            const Padding(
                              padding: EdgeInsets.only(top: 14),
                              child: LinearProgressIndicator(),
                            ),
                          if (_mode == SoloMode.loop)
                            OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _execute(_calculate),
                              icon: const Icon(Icons.alt_route_rounded),
                              label: Text(
                                plan == null
                                    ? 'Proposer une boucle'
                                    : 'Autre boucle',
                              ),
                            ),
                          if (_mode == SoloMode.free || plan != null) ...[
                            const SizedBox(height: 14),
                            if (blocked)
                              const Text(
                                'Terminez le suivi en cours avant de repartir.',
                              ),
                            const Text(
                              'Enregistrement GPS précis, même écran éteint, jusqu’à la pause ou la fin.',
                              style: TextStyle(fontSize: 13),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _busy || blocked
                                  ? null
                                  : () => _execute(_launch),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Démarrer le GPS'),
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
  const _Modes({required this.value, required this.select});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(13) * 23;
        Widget option(SoloMode mode, IconData icon, String label) {
          final selected = value == mode;
          final color = selected ? c.secondary : c.onSurfaceVariant;
          final text = Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: color,
              fontSize: 13,
            ),
          );
          final glyph = Icon(icon, size: 22, color: color);
          return Semantics(
            selected: selected,
            button: true,
            inMutuallyExclusiveGroup: true,
            child: Material(
              color: selected ? c.secondaryContainer : c.primaryContainer,
              animationDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: selected
                      ? c.secondary.withValues(alpha: .65)
                      : c.outlineVariant.withValues(alpha: .38),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  if (!selected) select(mode);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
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
                ),
              ),
            ),
          );
        }

        final options = [
          option(SoloMode.free, Icons.two_wheeler_rounded, 'Libre'),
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
