import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../event/widgets/event_workspace.dart';
import '../../fuel/fuel_repository.dart';
import '../../journey/navigation/guide_session.dart';
import '../../journey/navigation/guide_scene.dart';
import '../../ui/widgets/modal/ride_sheet.dart';
import '../guide_pack.dart';
import 'network.dart';
import 'preview.dart';
import 'road_graph.dart';
import 'shortcuts.dart';

/// Kept in the guidance page. The moving lock disposes this panel and all
/// transient previews immediately, without opening a second navigator.
class RescueTools extends StatefulWidget {
  final GuidePack saved;
  final GuideSession session;
  final VoidCallback changed;
  final VoidCallback applied;
  const RescueTools({
    super.key,
    required this.saved,
    required this.session,
    required this.changed,
    required this.applied,
  });
  @override
  State<RescueTools> createState() => _RescueToolsState();
}

class _RescueToolsState extends State<RescueTools> {
  GuideSession get ride => widget.session;
  int get now => DateTime.now().millisecondsSinceEpoch;
  bool get ready => widget.saved.available && ride.localReady(now);
  late final info = NetworkInfo.read(widget.saved.pack);
  final _result = GlobalKey();
  bool busy = false;
  String? issue;
  String grade = fuelTypes.first;
  late String category = ride.original.cycling ? 'water' : 'fuel';
  String mode = '';
  List<LocalChoice> choices = [];
  List<RoadSection> parts = [];
  RoadSection? selected;
  @override
  void initState() {
    super.initState();
    final key = widget.saved.library.session;
    if (key != null && !ride.original.cycling) {
      FuelPreferences('fuel.${key.host}.${widget.saved.pack.owner}')
          .read()
          .then((prefs) {
            if (mounted && mode.isEmpty && fuelTypes.contains(prefs['fuel'])) {
              setState(() => grade = prefs['fuel']);
            }
          })
          .catchError((_) {});
    }
  }

  Future<void> _calculate(String action, {RoadSection? section}) async {
    if (!ready || busy) return;
    final original = ride.original;
    final fix = ride.fix!;
    setState(() {
      mode = action;
      issue = null;
      choices = [];
      busy = true;
      selected = section;
      parts = [];
    });
    final pack = widget.saved.pack;
    try {
      switch (action) {
        case 'returns':
          choices = await localReturns(pack, ride);
        case 'stop':
          choices = await localStops(pack, ride, grade, category: category);
          if (choices.isEmpty) {
            issue = 'Aucun lieu compatible enregistré à moins de 20 km.';
          }
        case 'parts':
          parts = await localSections(pack, ride);
          if (parts.isEmpty) issue = 'Aucun tronçon vérifié entre deux intersections sur la suite du parcours.';
        case 'bypass':
          final result = await localBypass(pack, ride, section!);
          choices = [?result];
        case 'back':
          final journal = widget.saved.library.active;
          if (journal == null ||
              journal.event != pack.id ||
              journal.meta['activity'] != ride.original.activity) {
            issue =
                'Démarrez un journal GPS pour retrouver le chemin parcouru.';
            break;
          }
          final result = await localRetreat(
            pack,
            ride,
            journal.fixes,
            journal.gaps,
          );
          choices = [?result];
      }
      if (!mounted) return;
      if (!ready ||
          original != ride.original ||
          ride.fix!.point.distance(fix.point) > 20) {
        choices = [];
        parts = [];
        issue = 'Position à confirmer. Relancez le calcul à l’arrêt.';
      } else if (choices.isEmpty && parts.isEmpty) {
        issue ??= 'Liaison indisponible. Le tracé de départ est conservé.';
      }
    } catch (_) {
      if (mounted) issue = 'Lecture impossible. Testez la couverture dans la copie téléchargée.';
    } finally {
      if (mounted) {
        setState(() => busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final result = _result.currentContext;
          if (result != null) {
            Scrollable.ensureVisible(result, alignment: .1);
          }
        });
      }
    }
  }

  void _bypass(RoadSection section) {
    if (!ready || busy) return;
    ride.cancel();
    ride.blocked.addAll(section.keys);
    widget.changed();
    _calculate('bypass', section: section);
  }

  Widget _choice(LocalChoice choice) {
    final route = choice.route;
    final minutes = (choice.seconds / 60).ceil();
    final extra = (choice.extraSeconds / 60).round();
    final date = DateFormat('dd/MM/yyyy').format(choice.checked);
    final back = mode == 'back';
    return EventPanel(
      highlighted: route != null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          Text(choice.name, style: Theme.of(context).textTheme.titleMedium),
          Text(
            choice.verified
                ? 'Données du $date'
                : 'Copie du $date · Vérification inconnue',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            ),
          ),
          if (route != null || choice.known.length > 1 || selected != null)
            RescuePreview(
              lines: [back ? choice.known : ride.original.path],
              bypass: route?.path ?? [],
              closed: selected?.path ?? [],
            ),
          if (route == null)
            Text(
              choice.problem ?? 'Liaison indisponible',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            )
          else ...[
            Text(
              '${guideDistance(route.length)} · ≈ $minutes min${back ? '' : ' · ${extra >= 0 ? '+' : ''}$extra min sur le trajet'}',
            ),
            if (choice.skipped.isNotEmpty)
              Text('Pauses sautées · ${choice.skipped.join(', ')}'),
            if (back)
              const Text(
                'Aucune rupture ni restriction connue sur cette portion. Vérifiez les accès sur place.',
              ),
            FilledButton(
              onPressed: !ready || busy
                  ? null
                  : () {
                      if (!ready ||
                          !ride.followLocal(
                            route,
                            choice.target,
                            now,
                            retreat: back,
                          )) {
                        setState(
                          () => issue =
                              'La position a changé. Relancez le calcul.',
                        );
                        return;
                      }
                      widget.applied();
                    },
              child: Text(
                mode == 'stop'
                    ? 'Ajouter la pause'
                    : back
                    ? 'Guider jusqu’à l’embranchement'
                    : 'Suivre cette liaison',
                textAlign: TextAlign.center,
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
    final bike = ride.original.cycling;
    final compact = MediaQuery.textScalerOf(context).scale(14) > 19;
    final text = Theme.of(context).textTheme;
    if (!widget.saved.available || ride.arrived) return const SizedBox.shrink();
    return FutureBuilder<NetworkInfo?>(
      future: info,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator(
            semanticsLabel: 'Lecture de la zone de secours',
          );
        }
        final data = snapshot.data;
        if (data == null && ride.blocked.isEmpty && !ride.local) {
          return EventPanel(
            child: Row(
              spacing: 12,
              children: [
                if (!compact) const RideIconTile(Icons.alt_route_rounded),
                Expanded(
                  child: Column(
                    spacing: 6,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Recalcul local indisponible',
                        style: text.titleSmall,
                      ),
                      Text(
                        'Téléchargez une zone de secours dans Couverture hors connexion.',
                        style: text.bodySmall?.copyWith(
                          color: c.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        final inside =
            data?.cells.contains(
              cellAt(ride.fix?.point ?? ride.original.path.first),
            ) ??
            false;
        final enabled = ready && inside && !busy;
        final labels = {
          if (!bike) 'fuel': 'Station',
          'water': 'Fontaine',
          'workshop': 'Atelier',
          'stay': 'Hébergement',
          if (bike) 'pump': 'Pompe',
          if (bike) 'charging': 'Recharge',
          'shelter': 'Abri',
        };
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: EventPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Row(
                  children: [
                    const RideIconTile(Icons.offline_bolt_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Guidage hors connexion',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                Text(
                  !ready
                      ? 'Position à confirmer · À l’arrêt avec un GPS précis'
                      : !inside
                      ? 'Hors zone de calcul'
                      : 'Version ${data!.version} · ${DateFormat('dd/MM/yyyy').format(data.saved)} · OpenStreetMap',
                  style: text.bodySmall?.copyWith(color: c.onPrimaryContainer),
                ),
                if (ride.local)
                  OutlinedButton(
                    onPressed: !ready
                        ? null
                        : () {
                            if (ride.leaveLocal(now)) widget.applied();
                          },
                    child: const Text('Reprendre le tracé initial'),
                  )
                else ...[
                  RideSwitch(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Recalcul local automatique'),
                    subtitle: const Text(
                      'Après un écart confirmé, chercher sur ce téléphone une liaison vers le tracé.',
                    ),
                    value: ride.automaticLocal,
                    onChanged: !enabled
                        ? null
                        : (value) {
                            ride.cancel();
                            setState(() => ride.automaticLocal = value);
                            widget.changed();
                          },
                  ),
                  if (ride.off)
                    FilledButton(
                      onPressed: enabled && ride.deviated
                          ? () => _calculate('returns')
                          : null,
                      child: const Text('Comparer les retours'),
                    ),
                  if (!ride.off && ride.connector == null)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text(
                        'Pauses',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      leading: compact
                          ? null
                          : const RideIconTile(Icons.place_outlined),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const EventSectionTitle('Type de pause'),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: compact ? 8 : 0,
                          children: [
                            for (final entry in labels.entries)
                              ChoiceChip(
                                label: Text(entry.value),
                                selected: category == entry.key,
                                onSelected: !enabled
                                    ? null
                                    : (_) {
                                        setState(() {
                                          category = entry.key;
                                          choices = [];
                                          parts = [];
                                          issue = null;
                                        });
                                      },
                              ),
                          ],
                        ),
                        if (category == 'fuel') ...[
                          const SizedBox(height: 8),
                          const EventSectionTitle('Carburant'),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: compact ? 8 : 0,
                            children: [
                              for (final fuel in fuelTypes)
                                ChoiceChip(
                                  label: Text(fuel),
                                  selected: grade == fuel,
                                  onSelected: !enabled
                                      ? null
                                      : (_) {
                                          setState(() {
                                            grade = fuel;
                                            choices = [];
                                            issue = null;
                                          });
                                        },
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.search_rounded),
                          onPressed: enabled ? () => _calculate('stop') : null,
                          label: const Text(
                            'Chercher sur ce téléphone',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  if (bike)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text(
                        'Retour sur la trace',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      leading: compact ? null : const RideIconTile(Icons.undo),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton(
                          onPressed: enabled ? () => _calculate('back') : null,
                          child: const Text('Examiner le retour'),
                        ),
                      ],
                    ),
                  if (!ride.off)
                    OutlinedButton.icon(
                      onPressed: enabled ? () => _calculate('parts') : null,
                      icon: const Icon(Icons.block_outlined),
                      label: const Text(
                        'Conditions · Passage bloqué',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  if (parts.isNotEmpty && selected == null) ...[
                    Text(
                      'Choisissez le tronçon à éviter entre deux intersections.',
                      key: _result,
                    ),
                    for (final part in parts)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                        title: Text(
                          part.name.isEmpty ? 'Tronçon du parcours' : part.name,
                        ),
                        subtitle: Text(
                          '${guideDistance(part.start)} → ${guideDistance(part.end)}',
                        ),
                        children: [
                          RescuePreview(
                            lines: [ride.original.path],
                            closed: part.path,
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: enabled ? () => _bypass(part) : null,
                            child: const Text('Éviter ce tronçon'),
                          ),
                        ],
                      ),
                  ],
                ],
                if (ride.blocked.isNotEmpty) ...[
                  const Text(
                    'Passage bloqué sur cet appareil jusqu’à la fin du guidage. Aucun signalement au club.',
                  ),
                  TextButton(
                    onPressed: busy || !ready
                        ? null
                        : () {
                            ride.cancel();
                            ride.blocked.clear();
                            setState(() {
                              selected = null;
                              choices = [];
                              parts = [];
                              issue = null;
                            });
                            widget.changed();
                          },
                    child: const Text('Retirer les exclusions'),
                  ),
                ],
                if (busy) const LinearProgressIndicator(),
                if (issue != null)
                  Semantics(
                    key: _result,
                    liveRegion: true,
                    child: Text(issue!, style: TextStyle(color: c.error)),
                  ),
                if (choices.isNotEmpty) ...[
                  EventSectionTitle(
                    choices.length == 1 ? 'Proposition' : 'Propositions',
                    key: issue == null ? _result : null,
                  ),
                  for (final choice in choices) _choice(choice),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
