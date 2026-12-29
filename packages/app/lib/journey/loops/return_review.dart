import 'package:flutter/foundation.dart';
import 'package:hollybike/offline/guide_pack.dart';
import 'package:hollybike/offline/rescue/network.dart';
import 'package:material_ui/material_ui.dart';

import '../navigation/guide_conditions.dart';
import '../navigation/guide_route.dart';
import '../navigation/guide_session.dart';
import '../preview/route_preview.dart';
import 'models.dart';

typedef ReturnResolver = Future<GuideRoute?> Function(ReturnRequest request);

/// Snapshot of one stop. A suggestion must still be valid for this exact
/// route and location when the rider explicitly chooses to follow it.
class ReturnReview extends StatefulWidget {
  final GuideSession session;
  final GuidePack? saved;
  final ReturnResolver? online;
  final VoidCallback changed, applied;
  final int Function()? clock;
  const ReturnReview({
    super.key,
    required this.session,
    this.saved,
    this.online,
    required this.changed,
    required this.applied,
    this.clock,
  });

  @override
  State<ReturnReview> createState() => _ReturnReviewState();
}

class _ReturnReviewState extends State<ReturnReview> {
  GuideSession get session => widget.session;
  int get now => widget.clock?.call() ?? DateTime.now().millisecondsSinceEpoch;
  bool get ready =>
      session.localReady(now) &&
      session.connector == null &&
      session.pending == null &&
      !session.approachingStart &&
      !session.off &&
      !session.wrongWay;
  bool get valid =>
      ready &&
      session.original == _route &&
      session.fix!.point.distance(_start) <= 20 &&
      setEquals(_blocked, session.blocked);
  late GuideRoute _route;
  late Location _start;
  late Set<String> _blocked;
  late double _from;
  int? _stamp, _selected;
  int _revision = 0;
  bool _busy = false;
  final _links = <int, GuideRoute>{};
  double _target(int i) =>
      i == 1 ? _from + (_route.length - _from) * .65 : _route.length;

  Future<void> _review({bool network = false}) async {
    if (!ready || _busy) return;
    final revision = ++_revision;
    _route = session.original;
    _start = session.fix!.point;
    _from = session.at;
    _blocked = Set.of(session.blocked);
    final saved = widget.saved;
    setState(() {
      _selected = null;
      _stamp = now;
      _links.clear();
      _busy = true;
    });
    for (final i in [1, 2]) {
      final target = _target(i);
      final request = ReturnRequest(
        _start,
        _route.point(target),
        target,
        _route,
      );
      if (_start.distance(request.end) < 30 ||
          i == 1 && _route.length - target < 150) {
        continue;
      }
      GuideRoute? link;
      try {
        if (saved != null && saved.available) {
          link = await localReturn(saved.pack, request, _blocked);
          if (!saved.available) link = null;
        }
        if (network &&
            _blocked.isEmpty &&
            mounted &&
            valid &&
            revision == _revision) {
          link ??= await widget.online!(request);
        }
      } catch (_) {
        // Keep the other choices usable even if one liaison fails.
      }
      if (!mounted || revision != _revision || !valid) break;
      if (link != null &&
          link.activity == _route.activity &&
          link.length <= 100000 &&
          link.path.first.distance(_start) <= 25 &&
          link.path.last.distance(request.end) <= 20 &&
          (i == 2 || link.length < target - _from)) {
        _links[i] = link;
      }
    }
    if (mounted && revision == _revision) setState(() => _busy = false);
  }

  void _apply(int i) {
    final link = _links[i];
    if (valid && link != null && session.followLocal(link, _target(i), now)) {
      widget.applied();
    } else {
      setState(() => _stamp = null);
    }
  }

  void _shift(int minutes) {
    if (!ready) return;
    final target =
        session.returnDeadline ??
        now +
            guideSeconds(
                  session.original,
                  session.at,
                  session.original.length,
                ) *
                1000;
    setState(
      () => session.returnDeadline =
          ((target + 59999) ~/ 60000 + minutes) * 60000,
    );
    widget.changed();
  }

  Widget _choice(int i, int estimateTime) {
    final link = _links[i];
    final target = i == 0 ? _from : _target(i);
    final lost = [
      for (final stop in _route.checkpoints)
        if (stop.at > _from + 12 && stop.at < target - 1) stop,
    ];
    // Group plans may come from older roadbooks without a mandatory flag.
    // Always surface every skipped stop before a personal decision.
    final meeting = RegExp(
      r'\b(rdv|rendez[ -]?vous|regroupement|obligatoire)\b',
      caseSensitive: false,
    );
    final conflict = lost.any(
      (stop) =>
          const {
            'meeting',
            'regroup',
            'group',
            'mandatory',
            'rendezvous',
          }.contains(stop.kind) ||
          meeting.hasMatch(stop.name),
    );
    final available = i == 0 || link != null;
    final seconds =
        guideSeconds(_route, target, _route.length) +
        (link == null ? 0 : guideSeconds(link, 0, link.length));
    final eta = estimateTime + seconds * 1000 + session.pauseMillis;
    final spare = session.spareMinutes(eta);
    final c = Theme.of(context).colorScheme;
    final selected = _selected == i && link != null;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: selected ? c.secondaryContainer : c.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              onTap: link == null
                  ? null
                  : () => setState(() => _selected = selected ? null : i),
              title: Text(
                ['Trajet actuel', 'Boucle courte', 'Retour direct'][i],
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              trailing: link == null
                  ? null
                  : Icon(selected ? Icons.expand_less : Icons.expand_more),
              subtitle: Text(
                !available
                    ? _busy
                          ? 'Calcul…'
                          : 'Aucune liaison calculable'
                    : [
                        '${timeLabel(eta, reference: _stamp)} · ${durationLabel(((eta - estimateTime) / 60000).ceil())}',
                        if (spare != null)
                          marginLabel(spare, session.returnMargin),
                        if (lost.isNotEmpty)
                          '${conflict ? "Rendez-vous obligatoire" : "Arrêts évités"} · ${lost.map((s) => s.label).join(" · ")}',
                        if (i != 0 && lost.isEmpty) 'Arrêts préservés',
                      ].join('\n'),
              ),
            ),
            if (selected)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 150,
                      child: RoutePreview(
                        cacheOnly: true,
                        dashed: true,
                        lines: [link.path.map((p) => p.coordinates).toList()],
                        plan: [_route.path.map((p) => p.coordinates).toList()],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (conflict)
                      const Text(
                        'Conflit avec le groupe. Gardez le trajet actuel.',
                      )
                    else
                      FilledButton(
                        onPressed: _busy ? null : () => _apply(i),
                        child: Text(
                          lost.isEmpty
                              ? 'Suivre ce retour'
                              : 'Continuer sans ces arrêts',
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final estimateTime = now;
    final deadline = session.returnDeadline;
    final current = _stamp != null && valid;
    final canOnline = widget.online != null && session.blocked.isEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Retour prévu',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (deadline != null)
            Text(
              [
                'Rentrer avant ${timeLabel(deadline, reference: now)}',
                if (session.returnMargin > 0)
                  'Marge visée ${durationLabel(session.returnMargin)}',
                if (session.pauseMillis > 0)
                  'Pauses restantes ${durationLabel((session.pauseMillis / 60000).ceil())}',
              ].join(' · '),
            ),
          if (session.local) ...[
            const Text(
              'Retour personnel actif. Le parcours du groupe reste inchangé.',
            ),
            TextButton(
              onPressed: session.localReady(now)
                  ? () {
                      if (session.leaveLocal(now)) widget.applied();
                    }
                  : null,
              child: const Text('Reprendre le trajet initial'),
            ),
          ] else if (!ready)
            const Text(
              'À l’arrêt, sur le parcours et avec une position précise. Terminez tout détour en cours.',
            )
          else ...[
            if (_stamp != null)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    deadline == null ? 'Fixer une limite' : 'Ajuster la limite',
                  ),
                  TextButton(
                    onPressed: () => _shift(-15),
                    child: const Text('−15 min'),
                  ),
                  TextButton(
                    onPressed: () => _shift(15),
                    child: const Text('+15 min'),
                  ),
                ],
              ),
            if (_stamp != null && !current)
              const Text('Position ou trajet modifié. Recalculez les options.'),
            if (current) ...[
              Text(
                'Estimation à ${timeLabel(estimateTime, reference: now)} · Hors trafic. Choix personnel.',
              ),
              for (var i = 0; i < 3; i++) _choice(i, estimateTime),
              if (!_busy && _links.length < 2)
                const Text(
                  'Une liaison manque ou ne raccourcit pas le trajet. Le guidage reste inchangé.',
                ),
              if (canOnline && _links.length < 2 && !_busy) ...[
                const Text(
                  'En ligne, votre position et les points à rejoindre seront transmis pour le calcul.',
                ),
                OutlinedButton(
                  onPressed: () => _review(network: true),
                  child: const Text('Rechercher en ligne'),
                ),
              ],
            ],
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () => _review(),
              icon: const Icon(Icons.alt_route_rounded),
              label: Text(
                current ? 'Actualiser hors ligne' : 'Revoir le retour',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
