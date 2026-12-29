import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/event_workspace.dart';
import 'board_page.dart';
import 'board_editor.dart';
import 'briefing_audio.dart';
import 'coordination.dart';
import 'coordination_api.dart';
import 'coordination_forms.dart';
import 'coordination_route.dart';
import 'group_board.dart';
import 'group_finish.dart';
import 'outing_board.dart';
import 'ride_group.dart';
import 'roll_call.dart';
import 'signal_sheet.dart';

class CoordinationView extends StatefulWidget {
  final GroupDay day;
  final CoordinationApi? api;
  final DayTab initial;
  final int? target;
  final BoardData? draft;
  final VoidCallback clearDraft;
  final Future<void> Function() refresh;
  final ValueChanged<BoardTool> board;
  final DaySubmit submit;
  const CoordinationView({
    super.key,
    required this.day,
    required this.api,
    required this.initial,
    required this.target,
    required this.draft,
    required this.clearDraft,
    required this.refresh,
    required this.board,
    required this.submit,
  });
  @override
  State<CoordinationView> createState() => _CoordinationViewState();
}

class _CoordinationViewState extends State<CoordinationView> {
  late DayTab tab = widget.initial;
  bool missingOnly = false;
  int? selected;
  final _scroll = ScrollController();
  final _tabs = {for (final entry in DayTab.values) entry: GlobalKey()};
  Coordination get day => widget.day.coordination;
  OutingBoard get board => widget.day.board!;
  RideGroup get group => board.group;
  RideMember get me => group.me;
  Departure? get mine => day.forMember(group.self);
  DaySubmit get submit => widget.submit;
  String name(int? id) => group.byId(id)?.name ?? 'Membre';
  ColorScheme get colors => Theme.of(context).colorScheme;
  TextTheme get fonts => Theme.of(context).textTheme;

  @override
  void initState() {
    super.initState();
    if (tab != DayTab.next) _revealTab();
  }

  void _revealTab() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selected = _tabs[tab]?.currentContext;
      if (selected != null) {
        Scrollable.ensureVisible(selected, alignment: .5);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _switch(DayTab next, {int? branch}) {
    setState(() {
      tab = next;
      selected = branch;
      missingOnly = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _revealTab();
  }

  Widget _panel(List<Widget> children, {bool highlighted = false}) =>
      EventPanel(
        highlighted: highlighted,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: children,
        ),
      );

  Widget _link(
    String label,
    IconData icon,
    VoidCallback onTap, {
    String? detail,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: colors.secondary),
    title: Text(label),
    subtitle: detail == null ? null : Text(detail),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );

  Future<void> _act(Departure b, String action, String title, {int? target}) =>
      editDay(
        context,
        BranchActionEditor(day, board, b, action, title, target: target),
        submit,
        '$title ?',
      );

  @override
  Widget build(BuildContext context) {
    final mealOnly = day.mealOnly;
    final pending = mealOnly
        ? 0
        : day.requests.where((r) => r.pending.contains(group.self)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!mealOnly)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: RideSpacing.inset,
              vertical: 4,
            ),
            child: Row(
              spacing: 8,
              children: [
                for (final entry in DayTab.values)
                  ChoiceChip(
                    key: _tabs[entry],
                    showCheckmark: false,
                    selected: entry == tab,
                    label: Text(
                      entry == DayTab.requests && pending > 0
                          ? '${entry.label} · $pending'
                          : entry.label,
                    ),
                    onSelected: (_) => _switch(entry),
                  ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.refresh,
            child: SingleChildScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                RideSpacing.inset,
                10,
                RideSpacing.inset,
                28,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: RideSpacing.gap,
                children: [
                  if (mealOnly)
                    _meal()
                  else
                    ...switch (tab) {
                      DayTab.next => _next(),
                      DayTab.departures => _departures(),
                      DayTab.requests => _requests(),
                      DayTab.meeting => _meeting(),
                    },
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _post(Departure branch) async {
    final api = widget.api!;
    final version = day.version;
    if (group.live &&
        !await confirmGroupStop(
          context,
          'Préparer la consigne pour ${branch.name} ?',
        )) {
      return;
    }
    if (!mounted) return;
    await composePost(
      context,
      group,
      (change) async {
        try {
          final current = await api.read();
          if (current.version != version ||
              current.branch(branch.id)?.open != true) {
            return 'Le départ a changé. Vérifiez le groupe avant de publier.';
          }
          await api.board.call(change);
          return null;
        } catch (_) {
          return 'Envoi non confirmé. Vérifiez les messages avant de réessayer.';
        }
      },
      branch: branch.id,
      branchTitle: day.title(branch),
    );
    if (mounted) await widget.refresh();
  }

  List<Widget> _next() {
    final b =
        day.branch(selected) ??
        mine ??
        (me.organizer ? day.branches.firstOrNull : null);
    final announcement = board.posts
        .where(
          (p) =>
              p.announcement &&
              (p.branch == null || p.branch == b?.id) &&
              (p.pace == null || p.pace == (b?.pace ?? me.pace)),
        )
        .fold<BoardPost?>(
          null,
          (latest, p) => latest == null || p.at > latest.at ? p : latest,
        );
    final plan = board.plans
        .where((p) => p.published && p.step == (b?.step ?? board.current?.step))
        .firstOrNull;
    final aid = board.incidents
        .where(
          (i) =>
              !i.closed &&
              (b == null || b.members.contains(i.member) || i.helper == me.id),
        )
        .length;
    final answers = day.requests.where((r) => r.pending.contains(me.id)).length;
    return [
      if (me.organizer && day.branches.length > 1) _selector(b),
      if (b == null) ...[
        if (board.current case final stop?)
          _panel([
            const EventSectionTitle('Appel en cours'),
            Text(stop.name, style: fonts.titleLarge),
            Text(
              callSummary(stop, group.members, board.stepActivities[stop.step]),
            ),
            if (plan != null)
              _link(
                'Plan B · version ${plan.version}',
                Icons.alt_route_rounded,
                () => widget.board(BoardTool.plans),
              ),
            _link(
              'Appel au regroupement',
              Icons.fact_check_outlined,
              () => widget.board(BoardTool.rollCall),
            ),
          ], highlighted: true),
        _panel([
          Text(
            day.branches.isEmpty
                ? 'Aucun départ prévu'
                : 'Choisissez votre départ',
            style: fonts.titleLarge,
          ),
          Text(
            me.organizer
                ? 'Associez une étape, une heure de départ et une première jonction.'
                : 'Votre groupe pourra vous attendre à la prochaine jonction sans partage GPS.',
          ),
          FilledButton(
            onPressed: () => _switch(DayTab.departures),
            child: Text(
              me.organizer ? 'Préparer les départs' : 'Voir les départs',
            ),
          ),
        ], highlighted: board.current == null),
      ] else ...[
        _summary(b, plan),
        if (me.organizer && b.open && widget.api != null)
          OutlinedButton.icon(
            icon: const Icon(Icons.campaign_outlined),
            label: const Text('Consigne de ce groupe'),
            onPressed: () => _post(b),
          ),
      ],
      if (aid > 0)
        _panel([
          _link(
            '$aid demande${aid > 1 ? 's' : ''} d’aide en cours',
            Icons.support_rounded,
            () => widget.board(BoardTool.assistance),
            detail: 'Ouvrir Incidents et assistance',
          ),
        ], highlighted: true),
      if (answers > 0)
        _panel([
          _link(
            '$answers accord${answers > 1 ? 's' : ''} en attente',
            Icons.how_to_reg_rounded,
            () => _switch(DayTab.requests),
            detail: 'Voir les demandes du groupe',
          ),
        ]),
      if (announcement != null)
        _panel([
          EventSectionTitle('Consigne · ${groupClock(announcement.at)}'),
          Text(announcement.text),
          if (announcement.required &&
              !announcement.confirmed.contains(me.id) &&
              announcement.concerns(me))
            OutlinedButton(
              onPressed: () => widget.board(BoardTool.messages),
              child: const Text('Ouvrir la consigne à confirmer'),
            ),
        ]),
      if (b != null && b.members.contains(me.id) && group.live && b.open)
        _presence(b),
      if (b != null && group.live && b.manages(me) && b.open) _decision(b),
      if (day.briefing.trim().isNotEmpty)
        _panel([
          EventSectionTitle(
            'Changements${day.updated > 0 ? ' · ${groupClock(day.updated)}' : ''}',
          ),
          Text(day.briefing),
          if (group.live)
            BriefingAudio(text: day.briefing, updated: day.updated),
        ]),
      if (b != null) ...[
        if (b.manages(me)) _roster(b),
        if (b.members.contains(me.id) || me.organizer)
          _panel([
            _link(
              'Voir mon départ',
              Icons.route_outlined,
              () => _switch(DayTab.departures, branch: b.id),
              detail: board.steps[b.step] ?? b.name,
            ),
            if (group.live)
              _link(
                'Appel au regroupement',
                Icons.fact_check_outlined,
                () => widget.board(BoardTool.rollCall),
              ),
          ]),
      ],
      _panel([
        _link(
          'Fin de la sortie',
          Icons.schedule_outlined,
          () => widget.board(BoardTool.finish),
          detail: [
            if (board.finish != null)
              'Fin prévue · ${finishTime(board.finish!)}',
            if (board.sharingUntil != null)
              'Mon partage GPS · au plus tard ${finishTime(board.sharingUntil!)}',
          ].join('\n'),
        ),
      ]),
    ];
  }

  Widget _selector(Departure? b) => Wrap(
    spacing: 8,
    children: [
      for (final entry in day.branches)
        ChoiceChip(
          label: Text(day.title(entry)),
          selected: entry == b,
          onSelected: (_) => setState(() {
            selected = entry.id;
            missingOnly = false;
          }),
        ),
    ],
  );

  Widget _summary(Departure b, GroupPlan? plan) {
    final count = day.count(b, group);
    final status = day.status(b, me.id);
    return _panel([
      EventSectionTitle('${day.title(b)} · ${ridePaces[b.pace] ?? b.pace}'),
      Text(
        b.meeting,
        style: fonts.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      Text(
        'Départ ${groupClock(b.depart)} · Jonction ${groupClock(b.at)}',
        style: fonts.titleMedium,
      ),
      if (b.closed != null)
        Text('Fermé · ${b.closed}', style: TextStyle(color: colors.error))
      else if (b.manages(me))
        Text(b.state, style: TextStyle(color: colors.secondary))
      else if (b.ready == 'go')
        const Text('Départ donné'),
      if (b.manages(me))
        Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            _figure(count.here, count.people, 'personnes'),
            _figure(count.presentVehicles, count.vehicles, b.vehicles),
          ],
        )
      else
        Text(
          'Ma présence · ${widget.draft != null ? 'Sur ce téléphone' : branchMarks[status] ?? (status == 'detached' ? 'En détachement' : 'Pas de réponse')}',
        ),
      if (b.kind == 'summit') ...[
        Text('Passage · ${b.window}'),
        if (b.climb != null)
          _Climb(key: ValueKey((b.id, b.climb)), total: b.climb!)
        else
          const Text('Montée restante inconnue'),
      ],
      if (plan == null)
        Text('Parcours · ${board.steps[b.step] ?? b.name}')
      else
        _link(
          'Plan B · version ${plan.version}',
          Icons.alt_route_rounded,
          () => widget.board(BoardTool.plans),
          detail: [
            plan.meeting,
            plan.confirmed.contains(me.id)
                ? 'Version confirmée'
                : 'À confirmer',
          ].join(' · '),
        ),
    ], highlighted: true);
  }

  Widget _figure(int current, int total, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$current sur $total',
        style: fonts.titleLarge?.copyWith(
          color: colors.secondary,
          fontWeight: FontWeight.w700,
        ),
      ),
      Text(label, style: fonts.bodyMedium),
    ],
  );

  Widget _presence(Departure b) {
    final draft = widget.draft;
    final status = day.status(b, me.id);
    if (status == 'detached') {
      return _panel([
        const Text('Votre retour reste à pointer.'),
        OutlinedButton(
          onPressed: () => _switch(DayTab.requests),
          child: const Text('Voir le détachement'),
        ),
      ]);
    }
    void mark(String state, String label) =>
        submit('$label ?', {'action': 'mark', 'branch': b.id, 'state': state});
    return _panel([
      EventSectionTitle('Mon pointage'),
      if (draft != null) ...[
        Text(
          'Sur ce téléphone · ${localMarks[draft['state']]}',
          style: TextStyle(color: colors.tertiary),
        ),
        if (draft['version'] != day.version)
          const Text(
            'Le groupe a changé. Vérifiez le pointage avant de le renvoyer.',
          ),
        FilledButton(
          onPressed: () => mark(draft['state'], 'Envoyer le pointage'),
          child: const Text('Envoyer le pointage'),
        ),
        TextButton(
          onPressed: widget.clearDraft,
          child: const Text('Effacer la réponse locale'),
        ),
      ] else ...[
        Text(branchMarks[status] ?? 'Pas de réponse'),
        if (status != 'here')
          FilledButton.icon(
            onPressed: () => mark('here', 'Confirmer mon arrivée'),
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: const Text('Je suis arrivé'),
          ),
        Wrap(
          spacing: 8,
          children: [
            if (status != 'pause')
              OutlinedButton(
                onPressed: () => mark('pause', 'Signaler une pause'),
                child: const Text('Je fais une pause'),
              ),
            if (status != 'left')
              TextButton(
                onPressed: () => mark('left', 'Rentrer de mon côté'),
                child: const Text('Je rentre de mon côté'),
              ),
          ],
        ),
      ],
    ]);
  }

  Widget _decision(Departure b) {
    final sweep = b.sweep == me.id || b.sweep == null && me.organizer;
    final lead = b.lead == me.id;
    return _panel([
      const EventSectionTitle('Feu vert du départ'),
      if (b.lead != 0) Text('Ouvreur · ${name(b.lead)}'),
      Text('Serre-file · ${b.sweep == null ? 'Non désigné' : name(b.sweep)}'),
      if (sweep && b.ready != 'go') ...[
        if (b.ready != 'ready')
          FilledButton(
            onPressed: () => submit('Confirmer que le groupe est prêt ?', {
              'action': 'ready',
              'branch': b.id,
              'state': 'ready',
            }),
            child: const Text('Mon groupe est prêt'),
          ),
        OutlinedButton(
          onPressed: () => _act(b, 'ready', 'Signaler un blocage'),
          child: const Text('Signaler un blocage'),
        ),
      ],
      if (lead && b.ready == 'ready')
        FilledButton(
          onPressed: () => submit('Donner le départ de ${b.name} ?', {
            'action': 'go',
            'branch': b.id,
          }),
          child: const Text('Donner le départ'),
        ),
      if (lead && b.ready != 'ready' && b.ready != 'go')
        const Text('En attente du feu vert du serre-file.'),
    ]);
  }

  Widget _roster(Departure b) {
    final people = group.members.where((m) => b.members.contains(m.id));
    final missing = day.count(b, group).missing;
    final detached = day.requests.where((r) => r.detached && r.branch == b.id);
    return _panel([
      EventSectionTitle('Équipages · ${people.length}'),
      for (final r in detached)
        Text(
          '${r.members.length} personnes rejoignent à ${r.meeting ?? b.meeting}',
        ),
      OutlinedButton(
        onPressed: () => setState(() => missingOnly = !missingOnly),
        child: Text(
          missingOnly
              ? 'Voir tout le groupe'
              : 'Voir les réponses manquantes ($missing)',
        ),
      ),
      if (missingOnly && missing == 0)
        const Text('Toutes les réponses ont été reçues.'),
      for (final member in people)
        if (!missingOnly || day.status(b, member.id) == null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              member.pilot != null
                  ? Icons.person_outline_rounded
                  : b.cycling
                  ? Icons.directions_bike
                  : Icons.two_wheeler_rounded,
            ),
            title: Text(member.name),
            subtitle: Text(
              [
                if (member.pilot != null) 'Passager de ${name(member.pilot)}',
                if (day.status(b, member.id) == 'detached')
                  'En détachement'
                else
                  branchMarks[day.status(b, member.id)] ?? 'Pas de réponse',
              ].join(' · '),
            ),
            onTap:
                group.live &&
                    member.pilot == null &&
                    member.id != b.lead &&
                    member.id != b.sweep
                ? () => _act(
                    b,
                    'transfer',
                    'Demander le transfert',
                    target: member.id,
                  )
                : null,
          ),
    ]);
  }

  List<Widget> _departures() {
    final focus = day.branch(selected) ?? mine ?? day.branches.firstOrNull;
    final api = widget.api;
    return [
      if (me.organizer)
        if (board.steps.isEmpty)
          _panel([
            const Text(
              'Ajoutez une étape à l’itinéraire avant de créer un départ.',
            ),
          ])
        else
          FilledButton.icon(
            onPressed: () => editDay(
              context,
              DepartureEditor(day, board),
              submit,
              'Enregistrer ce départ ?',
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Ajouter un départ'),
          ),
      if (focus == null)
        const Text('Aucun départ pour le moment.')
      else ...[
        _selector(focus),
        if (api != null)
          DepartureMap(
            key: ValueKey((focus.id, focus.step)),
            api: api,
            branch: focus,
            title: day.title(focus),
            canGuide: focus.open && focus.members.contains(me.id),
            refresh: widget.refresh,
          ),
        if (day.branches.any((b) => b.loop))
          const EventSectionTitle('Embranchement'),
        for (final b in day.branches)
          _panel([
            EventSectionTitle('${day.title(b)} · ${activityName(b.activity)}'),
            Text(
              '${b.kindTitle} · ${ridePaces[b.pace] ?? b.pace}',
              style: fonts.titleMedium,
            ),
            Text(
              '${finishTime(b.depart)} → ${b.meeting} · ${groupClock(b.at)}',
            ),
            Text(
              [
                if (b.meters != null) MinimalJourney.getDistanceLabel(b.meters),
                if (b.climb != null) '+${b.climb} m',
                'Effort · ${technicalLabels[b.effort] ?? 'Inconnu'}',
              ].join('   '),
            ),
            if (b.lead != 0) Text('Ouvreur · ${name(b.lead)}'),
            if (b.closed != null)
              Text('Fermé · ${b.closed}', style: TextStyle(color: colors.error))
            else if (b == mine)
              Text(
                'Mon départ · ${b.state}',
                style: TextStyle(color: colors.secondary),
              )
            else if (b.manages(me))
              Text(b.state),
            if (day.canJoin(b, group))
              FilledButton(
                onPressed: () => submit(
                  'Rejoindre ${b.name} et retrouver le groupe à ${b.meeting} ?',
                  {'action': 'choose', 'branch': b.id},
                ),
                child: Text(
                  b.loop
                      ? 'Choisir la ${b.kindTitle.toLowerCase()}'
                      : 'Rejoindre ce départ',
                ),
              ),
            Wrap(
              spacing: 8,
              children: [
                if (focus != b)
                  TextButton(
                    onPressed: () => _switch(DayTab.departures, branch: b.id),
                    child: const Text('Voir sur la carte'),
                  ),
                if (me.organizer) ...[
                  TextButton(
                    onPressed: () => editDay(
                      context,
                      DepartureEditor(day, board, current: b),
                      submit,
                      'Enregistrer les modifications ?',
                    ),
                    child: const Text('Modifier'),
                  ),
                  TextButton(
                    onPressed: () => b.open
                        ? _act(b, 'close', 'Fermer ce parcours')
                        : submit('Rouvrir ${b.name} ?', {
                            'action': 'close',
                            'branch': b.id,
                            'text': '',
                          }),
                    child: Text(b.open ? 'Fermer' : 'Rouvrir'),
                  ),
                ],
              ],
            ),
          ], highlighted: b == mine),
        if (day.commonStep != null)
          _panel([
            const EventSectionTitle('Étape commune'),
            Text(board.steps[day.commonStep] ?? 'Étape indisponible'),
          ]),
        if (day.meeting != null)
          OutlinedButton(
            onPressed: () => _switch(DayTab.meeting),
            child: const Text('Rendez-vous commun'),
          ),
      ],
    ];
  }

  List<Widget> _requests() {
    final managed = day.branches.where((b) => b.manages(me));
    return [
      if (day.requests.isEmpty)
        _panel([const Text('Aucune demande en attente.')]),
      for (final r in day.requests)
        if (day.branch(r.branch) case final b?) _request(r, b),
      if (group.live)
        for (final b in managed)
          _panel([
            EventSectionTitle(day.title(b)),
            _link(
              'Demander le transfert',
              Icons.swap_horiz_rounded,
              () => _act(
                b,
                'transfer',
                'Demander le transfert',
                target: b.members.contains(widget.target)
                    ? widget.target
                    : null,
              ),
              detail: 'Déplacer un équipage avec son accord',
            ),
            if (b.open) ...[
              _link(
                'Créer un détachement',
                Icons.call_split_rounded,
                () => _act(b, 'detach', 'Créer un détachement'),
                detail: 'Accompagnant et point de retour',
              ),
              if ((b.lead == me.id || me.organizer) &&
                  !day.requests.any(
                    (r) => r.kind == 'relay' && r.branch == b.id,
                  ))
                _link(
                  'Proposer la relève',
                  Icons.handshake_outlined,
                  () => _act(b, 'relay', 'Proposer la relève'),
                  detail: 'Ouvreur · ${name(b.lead)}',
                ),
            ],
          ])
      else
        const Text(
          'Transferts, détachements et relèves sont disponibles pendant la sortie, à l’arrêt.',
        ),
    ];
  }

  Widget _request(BranchRequest r, Departure b) {
    final answer = r.pending.contains(me.id);
    final relay = r.kind == 'relay';
    final dest = day.branch(r.to);
    final label = relay ? 'Accepter la relève' : 'Accepter le transfert';
    return _panel([
      EventSectionTitle(
        relay
            ? 'Relève de l’ouvreur'
            : r.detached
            ? 'Détachement'
            : 'Transfert',
      ),
      Text(r.members.map(name).join(' + '), style: fonts.titleMedium),
      Text([day.title(b), if (dest != null) day.title(dest)].join(' → ')),
      if (relay) ...[
        Text('${board.steps[b.step] ?? b.name} · ${b.meeting}'),
        if (r.until != null) Text('Fin de la relève · ${finishTime(r.until!)}'),
        Text('Ouvreur en fonction · ${name(b.lead)}'),
      ],
      if (r.meeting != null) Text('Retour attendu · ${r.meeting}'),
      if (dest != null)
        Text('Prochaine jonction · ${dest.meeting} à ${groupClock(dest.at)}'),
      if (r.text != null) Text(r.text!),
      if (r.pending.isNotEmpty)
        Text('Accords attendus · ${r.pending.map(name).join(', ')}'),
      if (answer) ...[
        FilledButton(
          onPressed: () => submit('$label ?', {
            'action': 'answer',
            'id': r.id,
            'value': true,
          }),
          child: Text(label),
        ),
        TextButton(
          onPressed: () => submit('Refuser cette demande ?', {
            'action': 'answer',
            'id': r.id,
            'value': false,
          }),
          child: const Text('Refuser'),
        ),
      ],
      if (r.detached && b.manages(me))
        OutlinedButton(
          onPressed: () => submit('Tout le détachement est revenu ?', {
            'action': 'rejoin',
            'id': r.id,
          }),
          child: const Text('Pointer le retour'),
        ),
      if (relay &&
          r.pending.isEmpty &&
          (me.organizer || b.lead == me.id || r.members.contains(me.id)))
        OutlinedButton(
          onPressed: () => submit('Rendre la conduite au titulaire ?', {
            'action': 'endRelay',
            'id': r.id,
          }),
          child: const Text('Terminer la relève'),
        ),
    ], highlighted: answer);
  }

  Future<void> _editMeeting([String? place]) => editDay(
    context,
    MeetingEditor(day, board, proposed: place),
    submit,
    'Envoyer le nouveau rendez-vous au groupe ?',
  );

  List<Widget> _meeting() {
    final api = widget.api;
    return [
      if (me.organizer)
        FilledButton.icon(
          onPressed: () => _editMeeting(),
          icon: const Icon(Icons.edit_calendar_outlined),
          label: const Text('Rendez-vous commun'),
        ),
      for (final b in day.branches.where((b) => b.open))
        _panel([
          EventSectionTitle('${day.title(b)} · ${activityName(b.activity)}'),
          Text(
            '${groupClock(b.depart)} → ${b.meeting}',
            style: fonts.titleMedium,
          ),
          Text(
            b.window,
            style: fonts.titleLarge?.copyWith(color: colors.secondary),
          ),
          if (b.source != null) Text(b.source!),
          if (b.manages(me))
            OutlinedButton(
              onPressed: () => _act(b, 'eta', 'Déclarer une arrivée'),
              child: const Text('Déclarer une arrivée'),
            ),
        ], highlighted: b == mine),
      if (me.organizer &&
          api != null &&
          day.branches.where((b) => b.open).length >= 2)
        CompareMeetings(api: api, day: day, select: _editMeeting),
      _meal(),
      if (mine != null)
        OutlinedButton(
          onPressed: () => _switch(DayTab.departures, branch: mine!.id),
          child: const Text('Voir mon départ'),
        ),
    ];
  }

  Widget _meal() => _panel([
    const EventSectionTitle('Déjeuner · Rendez-vous commun'),
    Text(day.meeting ?? 'Lieu à préciser', style: fonts.headlineSmall),
    if (day.at != null) Text(finishTime(day.at!), style: fonts.titleLarge),
    if (!day.mealOnly && day.commonStep != null)
      Text('Étape commune · ${board.steps[day.commonStep] ?? 'À préciser'}'),
    if (day.meal.isNotEmpty) ...[
      const Divider(),
      Text(
        '${day.meal.fold(0, (n, m) => n + m.people)} personnes attendues',
        style: fonts.titleMedium,
      ),
      for (final line in day.meal)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Text(
              '${activityName(line.activity)} · ${arrivalWindow(line.from, line.until)}',
              style: fonts.titleSmall,
            ),
            Text(
              '${line.people} personnes · ${line.vehicles} ${line.activity == 'moto' ? 'motos' : 'vélos'} · ${line.late} en retard',
            ),
          ],
        ),
    ],
  ], highlighted: true);
}

/// Manual progress is private and deliberately independent of GPS and presence.
class _Climb extends StatefulWidget {
  final int total;
  const _Climb({super.key, required this.total});
  @override
  State<_Climb> createState() => _ClimbState();
}

class _ClimbState extends State<_Climb> {
  int? done;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Text(
        done == null
            ? 'Montée totale · ${widget.total} m'
            : '${widget.total - done!} m à monter selon votre saisie',
      ),
      TextField(
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Montée déjà effectuée (m)',
          helperText: 'Sur ce téléphone uniquement',
        ),
        onChanged: (value) => setState(() {
          final amount = int.tryParse(value);
          done = amount != null && amount >= 0 && amount <= widget.total
              ? amount
              : null;
        }),
      ),
    ],
  );
}
