part of 'season.dart';

class _SeasonFact extends StatelessWidget {
  const _SeasonFact(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: theme.colorScheme.secondary),
        ),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
        ),
      ],
    );
  }
}

/// Keep the same fields mounted when larger text needs two rows.
class _SeasonPair extends StatelessWidget {
  const _SeasonPair({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final half = (box.maxWidth - 12) / 2;
      final paired =
          children.length == 2 &&
          half >= MediaQuery.textScalerOf(context).scale(14) * 9.5;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children)
            SizedBox(width: paired ? half : box.maxWidth, child: child),
        ],
      );
    },
  );
}

class _SeasonStats extends StatelessWidget {
  const _SeasonStats(this.metrics);

  final List<(String, String)> metrics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _SeasonPair(
      children: [
        for (final (label, value) in metrics)
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: theme.colorScheme.secondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

DateTime _monday(DateTime now) =>
    DateTime(now.year, now.month, now.day - now.weekday + 1);
DateTime _addDay(DateTime d, int n, [int hour = 0]) =>
    DateTime(d.year, d.month, d.day + n, hour);
bool _onDay(int epoch, DateTime day) =>
    DateUtils.isSameDay(DateTime.fromMillisecondsSinceEpoch(epoch), day);
const _days = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
const _kinds = {
  'endurance': 'Endurance',
  'technique': 'Technique',
  'distance': 'Distance',
  'ascent': 'Dénivelé',
};
String _unit(String kind) => switch (kind) {
  'distance' => 'm',
  'ascent' => 'm D+',
  _ => 'min',
};
String _block(JsonMap b) =>
    '${b['repeat'] ?? 1} × ${b['unit'] == 'meters' ? _km(b['target']) : _time(b['target'])}';
JsonMap _base(int start, {JsonMap? event}) => {
  'id': 0,
  'name': event?['name'] ?? 'Endurance',
  'start': event?['start'] ?? start,
  'event': ?event?['id'],
  'activity': cycleLabels.containsKey(event?['activity'])
      ? event!['activity']
      : 'road',
  'kind': 'endurance',
  'target': 45,
  'blocks': <JsonMap>[
    {'name': 'Échauffement', 'unit': 'seconds', 'target': 600, 'repeat': 1},
    {'name': 'Endurance', 'unit': 'seconds', 'target': 1800, 'repeat': 1},
    {'name': 'Récupération', 'unit': 'seconds', 'target': 300, 'repeat': 1},
  ],
};

List<JsonMap> weekSuggestions(
  DateTime start,
  JsonMap goal,
  List<JsonMap> sessions,
  List<JsonMap> outings,
  DateTime now,
) {
  final suggestions = <JsonMap>[];
  for (int n = 0; n < 7; n++) {
    final day = _addDay(start, n, 9);
    final deadline = DateTime.fromMillisecondsSinceEpoch(goal['date']);
    if (day.isBefore(DateUtils.dateOnly(now)) ||
        DateUtils.dateOnly(day).isAfter(deadline) ||
        sessions.any((s) => _onDay(s['start'], day))) {
      continue;
    }
    final club = outings
        .where(
          (o) =>
              _onDay(o['start'], day) &&
              o['start'] >= now.millisecondsSinceEpoch &&
              !sessions.any((s) => s['event'] == o['id']),
        )
        .firstOrNull;
    if (club == null &&
        (!(goal['days'] as List).contains(day.weekday) || day.isBefore(now))) {
      continue;
    }
    suggestions.add(_base(day.millisecondsSinceEpoch, event: club));
  }
  return suggestions;
}

extension _Agenda on _SeasonState {
  Future<void> goal() async {
    final old = data['goal'];
    final g = <String, dynamic>{
      'name': '',
      'date': DateTime.now()
          .add(const Duration(days: 90))
          .millisecondsSinceEpoch,
      if (old != null) ...old as JsonMap,
    };
    final days = (old?['days'] as List? ?? [3, 6]).cast<int>().toSet();
    if (await _edit(
          context,
          'Mon objectif',
          'Enregistrer l’objectif',
          (refresh) => [
            _text(g, 'name', 'Objectif de saison', icon: Icons.flag_outlined),
            _when(g, 'date', refresh, day: true, label: 'Échéance'),
            Text(
              'Mes jours disponibles',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final (i, label) in _days.indexed)
                  FilterChip(
                    label: Text(label),
                    selected: days.contains(i + 1),
                    onSelected: (on) => refresh(() {
                      if (on) {
                        days.add(i + 1);
                      } else {
                        days.remove(i + 1);
                      }
                    }),
                  ),
              ],
            ),
          ],
          icon: Icons.flag_outlined,
          validate: () => days.isEmpty ? 'Choisissez au moins un jour.' : null,
        ) &&
        mounted) {
      await submit({
        'action': 'goal',
        'goal': {...g, 'days': days.toList()..sort()},
      });
    }
  }

  Future<void> plan() async {
    final items = weekSuggestions(
      monday,
      data['goal'],
      sessions,
      outings,
      DateTime.now(),
    );
    if (items.isEmpty) {
      notice(
        'Aucun créneau libre avant votre objectif cette semaine. Essayez la semaine suivante.',
      );
      return;
    }
    final chosen = items.toSet();
    final ok = await _edit(
      context,
      'Planifier ma semaine',
      'Ajouter au calendrier',
      (refresh) => [
        const Text(
          'Les jours déjà planifiés sont réservés. Une sortie du club devient une seule séance liée. Vous pouvez ajuster chaque séance après ajout.',
        ),
        for (final item in items)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: chosen.contains(item),
            title: Text(item['name']),
            subtitle: Text(
              "${_date(item['start'])} · ${item['event'] == null ? '45 min' : 'Sortie du club'}",
            ),
            onChanged: (v) => refresh(() {
              if (v!) {
                chosen.add(item);
              } else {
                chosen.remove(item);
              }
            }),
          ),
      ],
      icon: Icons.date_range_rounded,
      validate: () => chosen.isEmpty ? 'Choisissez un créneau.' : null,
    );
    if (ok && mounted) {
      await submit({'action': 'week', 'sessions': chosen.toList()});
    }
  }

  Future<void> editSession({
    JsonMap? session,
    JsonMap? group,
    JsonMap? outing,
  }) async {
    final existing = sessions
        .where(
          (s) =>
              s['event'] != null &&
              s['event'] == (group?['event'] ?? outing?['id']),
        )
        .firstOrNull;
    if (existing != null) {
      notice('Cette sortie est déjà associée à une séance.');
      session = existing;
      if (session['result'] != null) return;
    }
    final start = _addDay(monday, 0, 9);
    final now = DateTime.now();
    final item =
        <String, dynamic>{
            ...session ??
                group ??
                _base(
                  (start.isBefore(now) ? _addDay(now, 1, 9) : start)
                      .millisecondsSinceEpoch,
                  event: outing,
                ),
          }
          ..remove('result')
          ..remove('feeling');
    final blocks = _list(item['blocks']).map((b) => JsonMap.of(b)).toList();
    final available = outings.where(
      (o) =>
          !sessions.any((s) => s['id'] != item['id'] && s['event'] == o['id']),
    );
    final linked = {
      0: 'En solo',
      for (final o in available)
        o['id'] as int: "${o['name']} · ${_date(o['start'], day: true)}",
    };
    if (item['event'] != null) {
      linked.putIfAbsent(item['event'], () => item['name']);
    }
    final revision = data['revision'];
    final ok = await _edit(
      context,
      item['id'] == 0 ? 'Nouvelle séance' : 'Modifier la séance',
      'Enregistrer la séance',
      (refresh) => [
        _text(item, 'name', 'Nom de la séance', icon: Icons.edit_outlined),
        _options<int>(
          'Sortie associée',
          item['event'] ?? 0,
          linked,
          (v) => refresh(() {
            item['event'] = v == 0 ? null : v;
            final o = available.where((o) => o['id'] == v).firstOrNull;
            if (o != null) {
              item['start'] = o['start'];
              item['activity'] = o['activity'];
            }
          }),
          icon: Icons.group_outlined,
        ),
        if (item['event'] == null)
          _when(item, 'start', refresh)
        else
          Text("Horaire de la sortie · ${_date(item['start'])}"),
        _options<String>(
          'Vélo',
          item['activity'],
          cycleLabels,
          (v) => refresh(() => item['activity'] = v),
          icon: Icons.pedal_bike_rounded,
        ),
        _options<String>(
          'Objectif',
          item['kind'],
          _kinds,
          (v) => refresh(() => item['kind'] = v),
          icon: Icons.flag_outlined,
        ),
        _number(
          item,
          'target',
          'Cible (${_unit(item['kind'])})',
          min: 1,
          optional: true,
        ),
        Text(
          'Blocs dans l’ordre de la séance',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final (index, block) in blocks.indexed)
          Material(
            key: ObjectKey(block),
            color: Theme.of(context).colorScheme.primary.withValues(alpha: .5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: Theme.of(context).colorScheme.onPrimary
                    .withValues(alpha: .13),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (blocks.length > 1)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Bloc ${index + 1} sur ${blocks.length}',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .secondary,
                                ),
                          ),
                        ),
                        if (index > 0)
                          IconButton(
                            tooltip: 'Monter le bloc',
                            onPressed: () => refresh(() {
                              blocks.insert(index - 1, blocks.removeAt(index));
                            }),
                            icon: const Icon(Icons.arrow_upward),
                          ),
                        IconButton(
                          tooltip: 'Retirer le bloc',
                          onPressed: () =>
                              refresh(() => blocks.removeAt(index)),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  _text(block, 'name', 'Nom du bloc', max: 60),
                  _options<String>('Unité', block['unit'], const {
                    'seconds': 'Secondes',
                    'meters': 'Mètres',
                  }, (v) => refresh(() => block['unit'] = v)),
                  _SeasonPair(
                    children: [
                      _number(
                        block,
                        'target',
                        block['unit'] == 'seconds' ? 'Secondes' : 'Mètres',
                        min: 1,
                        max: block['unit'] == 'seconds' ? 604800 : 5000000,
                      ),
                      _number(block, 'repeat', 'Répétitions', min: 1, max: 20),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (blocks.length < 24)
          OutlinedButton.icon(
            onPressed: () => refresh(
              () => blocks.add({
                'name': 'Effort',
                'target': 180,
                'unit': 'seconds',
                'repeat': 4,
              }),
            ),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un bloc'),
          ),
      ],
      icon: Icons.timer_outlined,
      validate: () =>
          blocks.fold<int>(0, (n, b) => n + (b['repeat'] as int)) > 120
          ? '120 répétitions maximum par séance.'
          : null,
      save: () async {
        if (!mounted) return null;
        if (revision != data['revision']) {
          return 'Le calendrier a changé depuis l’ouverture. Vérifiez la séance dans le calendrier avant de reprendre la modification.';
        }
        if (item['event'] == null) {
          final match = available
              .where(
                (o) =>
                    o['activity'] == item['activity'] &&
                    _onDay(
                      o['start'],
                      DateTime.fromMillisecondsSinceEpoch(item['start']),
                    ),
              )
              .firstOrNull;
          if (match != null &&
              await _confirm(
                context,
                'Associer la sortie du club ?',
                "${match['name']} · ${_date(match['start'])}. L’horaire du club sera repris une seule fois.",
                'Associer',
              )) {
            item['event'] = match['id'];
            item['start'] = match['start'];
          }
        }
        if (!mounted) return null;
        final saved = await submit({
          'revision': revision,
          'action': 'session',
          'session': {...item, 'blocks': blocks.map(JsonMap.of).toList()},
        });
        return saved
            ? null
            : 'Séance non confirmée. Votre saisie reste ici. Vérifiez les informations et la connexion avant de réessayer.';
      },
    );
    if (ok && mounted) {
      update(
        () => monday = _monday(
          DateTime.fromMillisecondsSinceEpoch(item['start']),
        ),
      );
    }
  }

  Future<void> feeling(JsonMap s) async {
    final form = JsonMap.of(s);
    if (await _edit(
          context,
          'Mon ressenti',
          'Enregistrer mon ressenti',
          (_) => [
            _text(
              form,
              'feeling',
              'Comment s’est passée la séance ?',
              max: 600,
              optional: true,
              lines: 4,
            ),
          ],
          icon: Icons.edit_note_rounded,
          subtitle: 'Cette note reste privée, même dans une séance du club.',
        ) &&
        mounted) {
      await submit({
        'action': 'feeling',
        'id': s['id'],
        'feeling': form['feeling'] ?? '',
      });
    }
  }

  Widget sessionCard(JsonMap s) {
    final JsonMap? result = s['result'];
    final blocks = _list(s['blocks']);
    final laps = _list(result?['laps']);
    final total = blocks.fold<int>(0, (n, b) => n + (b['repeat'] as int? ?? 1));
    final done = <(int, int)>{
      for (final lap in laps)
        if (lap['state'] == 'done') (lap['block'] as int, lap['repeat'] as int),
    };
    final activity = records
        .where((r) => r['session'] == s['id'] && r['selected'] == true)
        .firstOrNull;
    return ClubCard(
      s['name'],
      icon: result != null ? Icons.check_circle_outline : Icons.directions_bike,
      children: [
        _SeasonFact(
          Icons.event_outlined,
          "${_date(s['start'])} · ${_activity(s['activity'])}${s['event'] == null ? '' : ' · Club'}",
        ),
        _SeasonFact(
          Icons.flag_outlined,
          "${_kinds[s['kind']]}${s['target'] == null ? '' : ' · ${s['target']} ${_unit(s['kind'])}'}",
        ),
        if (result == null) ...[
          for (final b in blocks) Text("${b['name']} · ${_block(b)}"),
          FilledButton.icon(
            icon: const Icon(Icons.play_arrow_rounded),
            onPressed: () => openTraining(
              context,
              session: s,
              bikes: cycles.keys.toList(),
              submit: submit,
            ),
            label: const Text('Démarrer la séance'),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => editSession(session: s),
                child: const Text('Modifier ou déplacer'),
              ),
              TextButton(
                onPressed: () async {
                  if (await _confirm(
                        context,
                        'Supprimer la séance ?',
                        s['name'],
                        'Supprimer',
                      ) &&
                      mounted) {
                    await submit({'action': 'removeSession', 'id': s['id']});
                  }
                },
                child: const Text('Supprimer'),
              ),
            ],
          ),
        ] else ...[
          Text(
            "${done.length} blocs sur $total · ${_time(result['seconds'])}",
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (total > 0)
            LinearProgressIndicator(
              value: (done.length / total).clamp(0, 1),
              color: Theme.of(context).colorScheme.secondary,
              borderRadius: BorderRadius.circular(8),
            ),
          Text(
            "${result['indoor'] == true ? 'En intérieur' : 'En extérieur'} · ${_km(result['meters'])}${result['declared'] == true ? ' · Déclaré' : ''}",
          ),
          if (result['bike'] != null)
            Text(
              bikeNames[result['bike']] ??
                  result['bike'].toString().split(':').last,
            ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Bilan des blocs'),
            children: [
              for (final (i, b) in blocks.indexed)
                for (int j = 0; j < (b['repeat'] ?? 1); j++)
                  _lap(
                    b,
                    j,
                    laps
                        .where((l) => l['block'] == i && l['repeat'] == j)
                        .toList(),
                  ),
            ],
          ),
          if (activity != null)
            OutlinedButton(
              onPressed: () => detail(activity),
              child: const Text('Voir les mesures'),
            ),
          if ((s['feeling'] ?? '').isNotEmpty) Text(s['feeling']),
          TextButton(
            onPressed: () => feeling(s),
            child: const Text('Enregistrer mon ressenti'),
          ),
        ],
      ],
    );
  }

  Widget _lap(JsonMap b, int j, List<JsonMap> attempts) {
    final time = b['unit'] == 'seconds';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text("${b['name']} · ${j + 1}"),
      subtitle: Text(
        [
          'Prévu · ${b['target']} ${time ? 's' : 'm'}',
          if (attempts.isEmpty) _missing,
          for (final l in attempts)
            "${const {'done': 'Terminé', 'skip': 'Passé', 'partial': 'Interrompu'}[l['state']]} · ${time ? _time(l['seconds']) : _km(l['meters'])} · ${_delta(b['target'], l[time ? 'seconds' : 'meters'], time ? 's' : 'm')}",
        ].join('\n'),
      ),
    );
  }

  Widget _dayHeading(DateTime day) => Semantics(
    header: true,
    child: LayoutBuilder(
      builder: (context, box) {
        final theme = Theme.of(context);
        final today = DateUtils.isSameDay(day, DateTime.now());
        return Row(
          spacing: 12,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .85),
              child: Text(
                DateFormat('EEEE d MMMM').format(day),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: today ? theme.colorScheme.secondary : null,
                ),
              ),
            ),
            const Expanded(child: Divider()),
          ],
        );
      },
    ),
  );

  Widget calendar() {
    final all = [...sessions]
      ..sort((a, b) => (a['start'] as int).compareTo(b['start']));
    final next = all
        .where(
          (s) =>
              s['result'] == null &&
              s['start'] >= DateTime.now().millisecondsSinceEpoch,
        )
        .firstOrNull;
    final JsonMap? objective = data['goal'];
    return ClubList(
      children: [
        ClubCard(
          objective?['name'] ?? 'Mon objectif',
          icon: Icons.flag_outlined,
          highlighted: true,
          children: [
            if (objective != null)
              _SeasonFact(
                Icons.event_outlined,
                "${_date(objective['date'], day: true)} · ${(objective['days'] as List).map((d) => _days[(d as int) - 1]).join(' · ')}",
              )
            else
              const Text(
                'Fixez une date et choisissez les jours où vous pouvez rouler.',
              ),
            if (next != null)
              Text(
                "À suivre · ${next['name']}\n${_date(next['start'])}",
                style: Theme.of(context).textTheme.titleMedium,
              ),
            if (objective != null)
              FilledButton.icon(
                icon: const Icon(Icons.date_range_rounded),
                onPressed: plan,
                label: const Text('Planifier ma semaine'),
              )
            else
              FilledButton.icon(
                icon: const Icon(Icons.flag_outlined),
                onPressed: goal,
                label: const Text('Définir mon objectif'),
              ),
            if (objective != null)
              TextButton.icon(
                onPressed: goal,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Modifier mon objectif'),
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 6,
              children: [
                for (final byWeek in [true, false])
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(byWeek ? 'Semaine' : 'Liste'),
                    selected: week == byWeek,
                    onSelected: (_) => update(() => week = byWeek),
                  ),
              ],
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Nouvelle séance'),
              onPressed: () => editSession(),
            ),
          ],
        ),
        if (week)
          Row(
            children: [
              IconButton(
                tooltip: 'Semaine précédente',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => update(() => monday = _addDay(monday, -7)),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () =>
                      update(() => monday = _monday(DateTime.now())),
                  child: Text(
                    "${DateFormat('dd MMM').format(monday)} – ${DateFormat('dd MMM yyyy').format(_addDay(monday, 6))}",
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Semaine suivante',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => update(() => monday = _addDay(monday, 7)),
              ),
            ],
          ),
        if (!week && all.isEmpty) const Text('Aucune séance au calendrier.'),
        for (int i = 0; i < (week ? 7 : 1); i++) ...[
          if (week) _dayHeading(_addDay(monday, i)),
          for (final item in all)
            if (!week || _onDay(item['start'], _addDay(monday, i)))
              sessionCard(item),
          for (final o in outings)
            if ((!week || _onDay(o['start'], _addDay(monday, i))) &&
                !all.any((s) => s['event'] == o['id']))
              RideSheetOption(
                icon: Icons.groups_outlined,
                title: o['name'],
                subtitle: "${_date(o['start'])} · Associer la sortie",
                trailing: const Icon(Icons.add),
                onTap: () => editSession(outing: o),
              ),
        ],
      ],
    );
  }
}
