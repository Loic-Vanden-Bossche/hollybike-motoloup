import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/event_workspace.dart';
import 'coordination.dart';
import 'coordination_api.dart';
import 'group_board.dart';
import 'outing_board.dart';
import 'signal_sheet.dart';

class DepartureMap extends StatefulWidget {
  final CoordinationApi api;
  final Departure branch;
  final String title;
  final bool canGuide;
  final Future<void> Function() refresh;
  const DepartureMap({
    super.key,
    required this.api,
    required this.branch,
    required this.title,
    required this.canGuide,
    required this.refresh,
  });
  @override
  State<DepartureMap> createState() => _DepartureMapState();
}

class _DepartureMapState extends State<DepartureMap> {
  final key = GlobalKey<RideMapState>();
  late Future<List<EventJourneyStep>> steps = widget.api.steps();
  bool busy = false;
  String? error;

  Future<void> _guide(EventJourneyStep step) async {
    if (busy ||
        !await confirmGroupStop(context, 'Guider sur ${widget.title} ?') ||
        !mounted) {
      return;
    }
    final api = widget.api;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final track = await key.currentState?.preparedTrack;
      if (track == null) throw const FormatException();
      final latest = (await api.read()).forMember(api.board.self);
      if (!mounted) return;
      if (latest == null ||
          !latest.open ||
          latest.id != widget.branch.id ||
          latest.step != step.id ||
          latest.activity != step.activity) {
        await widget.refresh();
        if (mounted) {
          error =
              'Le départ a changé. Vérifiez le parcours avant de reprendre.';
        }
        return;
      }
      final current = (await api.steps())
          .where((s) => s.id == step.id)
          .firstOrNull;
      if (!mounted) return;
      if (current?.journeyId != step.journeyId ||
          current?.activity != step.activity) {
        steps = api.steps();
        error = 'Le tracé a changé. Vérifiez la carte.';
        return;
      }
      await openGuidance(
        context,
        title: widget.title,
        track: Future.value(track),
        eventId: api.board.event,
        branchMember: api.board.self,
        stepId: step.id,
        pauses: step.pauses,
        activity: step.activity,
      );
    } catch (_) {
      if (mounted) {
        error = 'Tracé indisponible. Vérifiez la connexion et votre départ.';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: steps,
    builder: (context, snapshot) {
      if (!snapshot.hasError && !snapshot.hasData) {
        return const LinearProgressIndicator();
      }
      final step = snapshot.data
          ?.where(
            (s) =>
                s.id == widget.branch.step &&
                s.activity == widget.branch.activity,
          )
          .firstOrNull;
      if (step == null || step.journey.file == null) {
        return TextButton.icon(
          onPressed: () => setState(() => steps = widget.api.steps()),
          icon: const Icon(Icons.refresh),
          label: const Text('Carte indisponible · Réessayer'),
        );
      }
      return EventPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            EventSectionTitle(widget.title),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 215,
                child: RideMap(
                  key: key,
                  fileUrl: step.journey.file,
                  event: true,
                  title: widget.title,
                  onReady: () {},
                  onFallback: () {},
                ),
              ),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (widget.canGuide)
              FilledButton.icon(
                onPressed: busy ? null : () => _guide(step),
                icon: const Icon(Icons.navigation_outlined),
                label: Text(busy ? 'Vérification…' : 'Guider sur mon départ'),
              ),
          ],
        ),
      );
    },
  );
}

typedef ApproachCost = ({int? minutes, int? meters, String? error});

/// Both endpoints are published route points. Never infer a member's
/// whereabouts from their check-in or fall back to a car route for cyclists.
Future<ApproachCost> compareApproach(
  Location? origin,
  Location target,
  String activity,
  Future<BoardData> Function(BoardData) route,
) async {
  if (origin == null) {
    return (minutes: null, meters: null, error: 'Fin de tracé inconnue');
  }
  if (origin.distance(target) < 25) return (minutes: 0, meters: 0, error: null);
  try {
    final result = await route({
      'start': origin.coordinates,
      'end': target.coordinates,
      'profile': 'fast',
      if (activity != 'moto') ...{'activity': activity, 'variant': 'direct'},
      'avoidHighways': true,
      'avoidTolls': true,
    });
    if (result['error'] is String) {
      return (minutes: null, meters: null, error: result['error'] as String);
    }
    final shape = result['shape'];
    if (activity != 'moto' && result['cycle'] is! Map ||
        shape is! List ||
        shape.length < 2 ||
        Location.read(shape.first).distance(origin) > 50 ||
        Location.read(shape.last).distance(target) > 50 ||
        result['seconds'] is! int ||
        result['meters'] is! int) {
      throw const FormatException();
    }
    return (
      minutes: ((result['seconds'] as int) / 60).ceil(),
      meters: result['meters'] as int,
      error: null,
    );
  } catch (_) {
    return (minutes: null, meters: null, error: 'Accès non vérifié');
  }
}

class CompareMeetings extends StatefulWidget {
  final CoordinationApi api;
  final Coordination day;
  final ValueChanged<String> select;
  const CompareMeetings({
    super.key,
    required this.api,
    required this.day,
    required this.select,
  });
  @override
  State<CompareMeetings> createState() => _CompareMeetingsState();
}

class _CompareMeetingsState extends State<CompareMeetings> {
  RoadbookService? router;
  final results = <String, Map<int, ApproachCost>>{};
  bool busy = false;
  String? warning;
  List<Departure> get groups =>
      widget.day.branches.where((b) => b.open).toList();

  @override
  void didUpdateWidget(CompareMeetings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.day.version != widget.day.version) {
      router?.close();
      router = null;
      busy = false;
      results.clear();
      warning = null;
    }
  }

  @override
  void dispose() {
    router?.close();
    super.dispose();
  }

  Future<void> _compare() async {
    if (busy) return;
    final api = widget.api.board;
    final service = RoadbookService(
      api.client,
      api.session,
      api.event,
      api.self,
    );
    router = service;
    setState(() {
      busy = true;
      results.clear();
      warning = null;
    });
    bool active() => mounted && router == service;
    try {
      final steps = {for (final s in await widget.api.steps()) s.id: s};
      if (!active()) return;
      final options = <String, Location>{};
      final ends = <int, Location>{};
      for (final b in groups) {
        final step = steps[b.step];
        if (step == null || step.activity != b.activity) continue;
        final end = step.journey.end;
        if (end == null) continue;
        final point = Location(end.longitude, end.latitude);
        ends[b.id] = point;
        if (!options.values.any((p) => p.distance(point) < 25)) {
          options['${b.meeting} · ${widget.day.letter(b)}'] = point;
        }
      }
      final common = steps[widget.day.commonStep]?.journey.start;
      if (common != null) {
        final point = Location(common.longitude, common.latitude);
        if (!options.values.any((p) => p.distance(point) < 25)) {
          options[common.placeName ??
                  common.cityName ??
                  'Début de l’étape commune'] =
              point;
        }
      }
      if (options.length < 2) warning = 'Il faut deux points distincts. Vérifiez les fins de tracés et le départ de l’étape commune.';
      for (final option in options.entries.take(2)) {
        final costs = <int, ApproachCost>{};
        for (final group in groups) {
          costs[group.id] = await compareApproach(
            ends[group.id],
            option.value,
            group.activity,
            service.route,
          );
          if (!active()) return;
        }
        setState(() => results[option.key] = costs);
      }
    } catch (_) {
      if (active()) {
        warning = 'Impossible de comparer les accès. Vérifiez la connexion.';
      }
    } finally {
      service.close();
      if (active()) {
        setState(() {
          router = null;
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => EventPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const EventSectionTitle('Accès à la jonction'),
        const Text(
          'Détours estimés depuis la fin de chaque tracé, selon la pratique du groupe.',
        ),
        OutlinedButton(
          onPressed: busy ? null : _compare,
          child: Text(busy ? 'Calcul des accès…' : 'Comparer les lieux'),
        ),
        if (busy) const LinearProgressIndicator(),
        if (warning != null) Text(warning!),
        for (final option in results.entries) ...[
          Text(option.key, style: Theme.of(context).textTheme.titleMedium),
          for (final group in groups)
            if (option.value[group.id] case final cost?)
              Text('${widget.day.title(group)} · ${_detail(cost, group)}'),
          if (option.value.values.every((c) => c.error == null))
            TextButton(
              onPressed: busy ? null : () => widget.select(option.key),
              child: const Text('Proposer ce lieu'),
            )
          else
            const Text('Lieu écarté · un accès reste à vérifier.'),
        ],
      ],
    ),
  );

  String _detail(ApproachCost cost, Departure b) {
    if (cost.error != null) return cost.error!;
    final delta = cost.minutes! * 60000;
    return [
      if (cost.meters == 0)
        'Sans détour'
      else
        '+${MinimalJourney.getDistanceLabel(cost.meters)} · +${cost.minutes} min',
      if (b.from != null && b.until != null)
        '${groupClock(b.from! + delta)} – ${groupClock(b.until! + delta)}'
      else
        'Arrivée inconnue',
    ].join(' · ');
  }
}
