import 'dart:async';

import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/cycling/cycle_routes.dart';

import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/group/ride_group.dart' show StopCheck;
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'solo_options.dart';
import 'solo_plan.dart';
import 'solo_ride.dart';

/// IGN receives the explicit query only. The rider's position is used by
/// the route calculator once they have picked a destination.
class SoloPlaceSearch extends StatefulWidget {
  final bool enabled;
  final ValueChanged<(String, Point)> onSelect;
  const SoloPlaceSearch({
    super.key,
    required this.enabled,
    required this.onSelect,
  });

  @override
  State<SoloPlaceSearch> createState() => _SoloPlaceSearchState();
}

class _SoloPlaceSearchState extends State<SoloPlaceSearch> {
  final _query = TextEditingController();
  final _field = GlobalKey();
  final _firstMatch = GlobalKey();
  final _client = http.Client();
  final _places = <(String, Point)>[];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _search() async {
    if (_busy || !widget.enabled) return;
    final search = _query.text.trim();
    if (search.length < 3) {
      setState(() => _error = 'Saisissez au moins trois caractères.');
      _showFeedback();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _places.clear();
      _error = null;
      _busy = true;
    });
    try {
      final response = await _client
          .get(
            Uri.https('data.geopf.fr', '/geocodage/search', {
              'q': search,
              'index': 'address,poi',
              'limit': '6',
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (response.statusCode != 200) {
        _error = 'Recherche indisponible pour le moment.';
        return;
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
        _error = 'Aucun lieu trouvé en France. Précisez la ville.';
      }
    } catch (_) {
      _places.clear();
      _error = 'Recherche indisponible pour le moment.';
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _showFeedback();
      }
    }
  }

  void _showFeedback() {
    // The address field may already be at the bottom of the viewport.
    // Reveal only the first result and keep the query within reach.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !widget.enabled ||
          ModalRoute.isCurrentOf(context) == false) {
        return;
      }
      final target = (_places.isEmpty ? _field : _firstMatch).currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled && !_busy;
    final shortHint =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(16) * 20;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: _field,
          controller: _query,
          enabled: enabled,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          onChanged: (_) => setState(() {
            _places.clear();
            _error = null;
          }),
          decoration: InputDecoration(
            labelText: 'Lieu en France',
            hintText: shortHint ? 'Adresse' : 'Ville, adresse ou lieu',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            errorText: _error,
            errorMaxLines: 6,
            suffixIcon: IconButton(
              tooltip: 'Rechercher',
              icon: const Icon(Icons.search),
              onPressed: enabled ? _search : null,
            ),
          ),
        ),
        ContentReveal(
          ready: _places.isNotEmpty,
          child: Column(
            children: [
              if (_busy)
                const LinearProgressIndicator(
                  semanticsLabel: 'Recherche en cours',
                ),
              for (final (index, place) in _places.indexed)
                ListTile(
                  key: index == 0 ? _firstMatch : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  leading: Icon(
                    Icons.place_outlined,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                  title: Text(place.$1),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: enabled ? () => widget.onSelect(place) : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<SoloPlan?> chooseRideDestination(
  BuildContext context, {
  required SoloRide ride,
  required Stream<Position> fixes,
}) async {
  final session = context.read<AuthBloc>().state.authSession?.key;
  if (session == null || ride.saved) return null;
  final service = RoadbookService(context.read<DioClient>(), session, 0, null);
  try {
    return await showRideSheet<SoloPlan>(
      context: context,
      builder: (context) => RideDestinationSheet(
        cycle: ride.cycle,
        fixes: fixes,
        start: ride.path.firstOrNull,
        route: service.route,
      ),
    );
  } finally {
    service.close();
  }
}

/// One temporary leg, using the existing recording's position stream. The
/// underlying ride stays free even when the rider chooses to go back.
class RideDestinationSheet extends StatefulWidget {
  final Stream<Position> fixes;
  final Point? start;
  final Leg route;
  final CycleProfile? cycle;
  const RideDestinationSheet({
    super.key,
    required this.fixes,
    required this.start,
    required this.route,
    this.cycle,
  });

  @override
  State<RideDestinationSheet> createState() => _RideDestinationSheetState();
}

class _RideDestinationSheetState extends State<RideDestinationSheet>
    with WidgetsBindingObserver {
  final _stop = StopCheck();
  var _options = const SoloRouteOptions();
  late final StreamSubscription<Position> _gps;
  Timer? _timeout;
  Position? _last;
  bool _busy = false;
  String? _error;
  String? _status = 'Vérification de l’arrêt par GPS…';
  int _revision = 0;
  int get _now => DateTime.now().millisecondsSinceEpoch;
  bool get _ready => _status == null && _stop.stopped(_now);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _gps = widget.fixes.listen(
      _fix,
      onDone: () => _lock('GPS interrompu. Revenez à la balade.'),
      onError: (_) => _lock('Signal GPS interrompu.'),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _lock('Vérification de l’arrêt par GPS…');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timeout?.cancel();
    _gps.cancel();
    super.dispose();
  }

  void _lock(String message) {
    _timeout?.cancel();
    _stop.reset();
    _last = null;
    _statusChanged(message);
  }

  void _statusChanged(String? status) {
    if (_status == status) return;
    setState(() {
      _status = status;
      _revision++;
      _busy = false;
      _error = null;
    });
  }

  void _fix(Position p) {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final time = p.timestamp.millisecondsSinceEpoch;
    final last = _last;
    if (last != null && !p.timestamp.isAfter(last.timestamp)) return;
    if (coordinates([p.longitude, p.latitude]) == null ||
        !(p.accuracy >= 0 && p.accuracy <= 40) ||
        !(p.speed >= 0 && p.speed.isFinite) ||
        _now - time > 6000 ||
        time - _now > 2000) {
      _lock('En attente d’une position GPS précise.');
      return;
    }
    _stop.accept(
      now: _now,
      time: time,
      speed: p.speed,
      accuracy: p.accuracy,
      distance: last == null
          ? 0
          : Geolocator.distanceBetween(
              last.latitude,
              last.longitude,
              p.latitude,
              p.longitude,
            ),
    );
    _last = p;
    _timeout?.cancel();
    _timeout = Timer(
      Duration(milliseconds: 6001 + time - _now),
      () => _lock('Signal GPS perdu.'),
    );
    _statusChanged(
      _stop.stopped(_now)
          ? null
          : _stop.moving
          ? 'Arrêtez-vous pour choisir une destination.'
          : 'Vérification de l’arrêt par GPS…',
    );
  }

  Future<void> _route((String, Point) place) async {
    if (!_ready || _busy || ModalRoute.isCurrentOf(context) != true) return;
    final p = _last!;
    final id = _revision;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final planner = SoloPlanner(widget.route, (_) async => null);
      final plan = widget.cycle != null
          ? await cycleRoute(widget.route, widget.cycle!, [
              [p.longitude, p.latitude],
              place.$2,
            ], place.$1)
          : await planner.destination(
              [p.longitude, p.latitude],
              place.$2,
              place.$1,
              options: _options,
            );
      if (mounted &&
          id == _revision &&
          _ready &&
          ModalRoute.isCurrentOf(context) == true) {
        Navigator.of(context).pop(plan);
      }
    } catch (e) {
      if (mounted && id == _revision) {
        _error = e is FormatException
            ? e.message
            : 'Calcul impossible. Vérifiez la connexion.';
      }
    } finally {
      if (mounted && id == _revision) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _ready && !_busy;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          const RideSheetHeader(
            title: 'Où aller ?',
            subtitle: 'La balade libre continue.',
            icon: Icons.navigation_rounded,
          ),
          if (_status case final status?)
            Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    spacing: 10,
                    children: [
                      Icon(Icons.gps_fixed_rounded, color: colors.secondary),
                      Expanded(
                        child: Text(status, style: theme.textTheme.titleSmall),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (widget.cycle != null)
            Text(
              '${widget.cycle!.label} · Le serveur envoie la position et la destination au moteur vélo BRouter.',
            )
          else
            SoloRouteSettings(
              options: _options,
              onChanged: enabled
                  ? (options) => setState(() {
                      _options = options;
                      _error = null;
                    })
                  : null,
            ),
          if (widget.start case final start?)
            OutlinedButton.icon(
              icon: const Icon(Icons.flag_rounded),
              onPressed: enabled
                  ? () => _route(('Retour au départ', start))
                  : null,
              label: const Text('Retour au départ'),
            ),
          SoloPlaceSearch(enabled: enabled, onSelect: _route),
          if (_busy) const LinearProgressIndicator(),
          if (_error case final error?)
            Text(error, style: TextStyle(color: colors.error)),
          Text(
            'La recherche utilise l’IGN en France. Le calcul en ligne utilise votre position et la destination choisie.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onPrimaryContainer,
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
        ],
      ),
    );
  }
}
