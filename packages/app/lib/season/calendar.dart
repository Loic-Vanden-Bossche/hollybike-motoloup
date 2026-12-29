part of 'season.dart';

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
            _text(g, 'name', 'Objectif de saison'),
            _when(g, 'date', refresh, day: true, label: 'Échéance'),
            const Text('Mes jours disponibles'),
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
        _text(item, 'name', 'Nom de la séance'),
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
        ),
        _options<String>(
          'Objectif',
          item['kind'],
          _kinds,
          (v) => refresh(() => item['kind'] = v),
        ),
        _number(
          item,
          'target',
          'Cible (${_unit(item['kind'])})',
          min: 1,
          optional: true,
        ),
        const Divider(),
        const Text('Blocs dans l’ordre de la séance'),
        for (final (index, block) in blocks.indexed)
          Card(
            key: ObjectKey(block),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                spacing: 8,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _text(
                          block,
                          'name',
                          'Bloc ${index + 1}',
                          max: 60,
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
                      if (blocks.length > 1)
                        IconButton(
                          tooltip: 'Retirer le bloc',
                          onPressed: () =>
                              refresh(() => blocks.removeAt(index)),
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                  _options<String>('Unité', block['unit'], const {
                    'seconds': 'Secondes',
                    'meters': 'Mètres',
                  }, (v) => refresh(() => block['unit'] = v)),
                  Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: _number(
                          block,
                          'target',
                          block['unit'] == 'seconds' ? 'Secondes' : 'Mètres',
                          min: 1,
                          max: block['unit'] == 'seconds' ? 604800 : 5000000,
                        ),
                      ),
                      Expanded(
                        child: _number(
                          block,
                          'repeat',
                          'Répétitions',
                          min: 1,
                          max: 20,
                        ),
                      ),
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
            const Text(
              'Cette note reste privée, même dans une séance du club.',
            ),
            _text(
              form,
              'feeling',
              'Comment s’est passée la séance ?',
              max: 600,
              optional: true,
              lines: 4,
            ),
          ],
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
        Text(
          "${_date(s['start'])} · ${_activity(s['activity'])}${s['event'] == null ? '' : ' · Club'}",
        ),
        Text(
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
              Text(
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
              FilledButton(
                onPressed: plan,
                child: const Text('Planifier ma semaine'),
              ),
            OutlinedButton(
              onPressed: goal,
              child: Text(
                objective == null
                    ? 'Définir mon objectif'
                    : 'Modifier mon objectif',
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final byWeek in [true, false])
              ChoiceChip(
                showCheckmark: false,
                label: Text(byWeek ? 'Semaine' : 'Liste'),
                selected: week == byWeek,
                onSelected: (_) => update(() => week = byWeek),
              ),
            TextButton.icon(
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
          if (week)
            Text(
              DateFormat('EEEE d MMMM').format(_addDay(monday, i)),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          for (final item in all)
            if (!week || _onDay(item['start'], _addDay(monday, i)))
              sessionCard(item),
          for (final o in outings)
            if ((!week || _onDay(o['start'], _addDay(monday, i))) &&
                !all.any((s) => s['event'] == o['id']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.groups_outlined),
                title: Text(o['name']),
                subtitle: Text("${_date(o['start'])} · Associer la sortie"),
                trailing: const Icon(Icons.add),
                onTap: () => editSession(outing: o),
              ),
        ],
      ],
    );
  }
}
