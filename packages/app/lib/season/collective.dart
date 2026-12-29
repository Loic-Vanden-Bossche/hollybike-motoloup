part of 'season.dart';

class CollectiveView extends StatefulWidget {
  final JsonMap data;
  final String initial;
  final int? event;
  final ClubSubmit submit;
  final ClubRequest request;
  const CollectiveView({
    super.key,
    required this.data,
    required this.submit,
    required this.request,
    this.initial = 'Séances du club',
    this.event,
  });
  @override
  State<CollectiveView> createState() => _CollectiveState();
}

String _normal(String label) {
  var value = label.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  for (final pair in const [
    'aàâäáã',
    'eéèêë',
    'iîïíì',
    'oôöóòõ',
    'uüûùú',
    'cç',
    'nñ',
    'yÿý',
  ]) {
    value = value.replaceAll(RegExp('[${pair.substring(1)}]'), pair[0]);
  }
  return value;
}

class _CollectiveState extends State<CollectiveView> {
  late String tab = widget.initial;
  late int? event = widget.event;
  List<JsonMap> get events => _list(widget.data['events']);
  List<JsonMap> get goals => _list(widget.data['challenges']);
  void notice(String message) {
    if (mounted) _notice(context, message);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Tabs(
        const ['Séances du club', 'Défis', 'Récit de saison'],
        tab,
        (t) => setState(() => tab = t),
      ),
      Expanded(
        child: switch (tab) {
          'Défis' => challenges(),
          'Récit de saison' => _Book(
            data: widget.data,
            submit: widget.submit,
            request: widget.request,
            event: event,
          ),
          _ => team(),
        },
      ),
    ],
  );

  Future<void> prepare(JsonMap e) async {
    final old = e['session'];
    final draft = <String, dynamic>{'title': old?['title'] ?? ''};
    JsonMap base(String activity, String name) => {
      'name': name,
      'activity': activity,
      'minutes': 45,
      'gear': '',
      'meeting': '',
    };
    final options = old == null
        ? [base('road', 'Endurance'), base('mtb', 'Maniabilité')]
        : _list(old['options']).map(JsonMap.of).toList();
    final ready = await _edit(
      context,
      'Séances du club',
      'Proposer les variantes',
      (refresh) => [
        Text(e['name']),
        _text(draft, 'title', 'Objectif commun'),
        for (final (index, v) in options.indexed)
          Card(
            key: ObjectKey(v),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                spacing: 10,
                children: [
                  _text(v, 'name', 'Variante ${index + 1}', max: 60),
                  _options<String>(
                    'Vélo',
                    v['activity'],
                    cycleLabels,
                    (a) => refresh(() => v['activity'] = a),
                  ),
                  _number(v, 'minutes', 'Durée en minutes', min: 1, max: 720),
                  _text(v, 'gear', 'Matériel à prévoir', max: 160),
                  _text(v, 'meeting', 'Point de retour', max: 160),
                  if (options.length > 2)
                    TextButton(
                      onPressed: () => refresh(() => options.removeAt(index)),
                      child: const Text('Retirer la variante'),
                    ),
                ],
              ),
            ),
          ),
        if (options.length < 6)
          OutlinedButton(
            onPressed: () => refresh(() => options.add(base('gravel', ''))),
            child: const Text('Ajouter une variante'),
          ),
        const Text(
          'Les variantes sont verrouillées dès le premier choix d’un membre.',
        ),
      ],
      validate: () =>
          options.map((v) => _normal(v['name'])).toSet().length !=
              options.length
          ? 'Donnez un nom différent à chaque variante.'
          : null,
    );
    if (ready && mounted) {
      await widget.submit({
        'action': 'plan',
        'event': e['id'],
        'revision': old?['revision'] ?? 0,
        ...draft,
        'options': options,
      });
    }
  }

  Future<void> choose(JsonMap e, int? index) async {
    final s = e['session'];
    final label = index == null
        ? 'Retirer ma participation'
        : 'Choisir ma séance';
    final ok = await _confirm(
      context,
      label,
      index == null
          ? 'Le choix et la durée éventuellement communiquée seront retirés.'
          : "${s['options'][index]['name']} · L’encadrant verra votre participation et la variante choisie. Votre trace, votre ressenti et vos mesures restent privés. Un changement retire la durée déjà partagée.",
      label,
    );
    if (ok && mounted) {
      await widget.submit({
        'action': 'choose',
        'event': e['id'],
        'revision': s['revision'],
        'choice': index,
      });
    }
  }

  Future<void> share(JsonMap e, bool remove) async {
    final form = <String, dynamic>{};
    final s = e['session'];
    final ok = remove
        ? await _confirm(
            context,
            'Retirer ma durée ?',
            'L’encadrant verra uniquement votre choix de séance.',
            'Retirer',
          )
        : await _edit(
            context,
            'Partager ma durée',
            'Partager cette durée',
            (_) => [
              const Text(
                'Seule cette durée sera communiquée à l’encadrant. Vos relevés de capteurs et votre ressenti restent privés.',
              ),
              _number(form, 'minutes', 'Minutes effectuées', min: 1, max: 2880),
            ],
          );
    if (ok && mounted) {
      await widget.submit({
        'action': 'share',
        'event': e['id'],
        'revision': s['revision'],
        'seconds': remove ? null : form['minutes'] * 60,
      });
    }
  }

  Widget team() {
    final choices = events
        .where(
          (e) =>
              e['session'] != null ||
              e['manager'] == true &&
                  const {'Pending', 'Scheduled'}.contains(e['phase']),
        )
        .toList();
    if (choices.isEmpty) {
      return const ClubList(
        children: [
          ClubCard(
            'Séances du club',
            icon: Icons.groups_outlined,
            children: [
              Text(
                'Inscrivez-vous à une sortie proposant des variantes d’entraînement. Les organisateurs peuvent les préparer avant le départ.',
              ),
            ],
          ),
        ],
      );
    }
    final e =
        choices.where((e) => e['id'] == event).firstOrNull ?? choices.first;
    final JsonMap? s = e['session'];
    final upcoming =
        const {'Pending', 'Scheduled'}.contains(e['phase']) &&
        e['start'] > DateTime.now().millisecondsSinceEpoch;
    final options = _list(s?['options']), members = _list(s?['members']);
    return ClubList(
      children: [
        ClubCard(
          s?['title'] ?? 'Séance à préparer',
          icon: Icons.groups_outlined,
          highlighted: true,
          children: [
            _options<int>('Sortie', e['id'], {
              for (final o in choices)
                o['id']: "${o['name']} · ${_date(o['start'], day: true)}",
            }, (i) => setState(() => event = i)),
            Text(_date(e['start'])),
            if (upcoming && e['manager'] == true && members.isEmpty)
              FilledButton(
                onPressed: () => prepare(e),
                child: Text(
                  s == null ? 'Préparer une séance' : 'Modifier les variantes',
                ),
              ),
            if (s != null)
              const Text(
                'Seuls votre participation et votre choix sont visibles par l’encadrant. Le partage d’une durée reste facultatif.',
              ),
          ],
        ),
        for (final (index, o) in options.indexed)
          ClubCard(
            o['name'],
            icon: s?['choice'] == index ? Icons.check_circle_outline : null,
            children: [
              Text("${_activity(o['activity'])} · ${o['minutes']} min"),
              Text("Matériel · ${o['gear']}"),
              Text("Retour · ${o['meeting']}"),
              if (s?['choice'] == index) ...[
                if (upcoming)
                  FilledButton(
                    onPressed: () => openSeason(
                      context,
                      group: {
                        ..._base(e['start']),
                        'event': e['id'],
                        'name': o['name'],
                        'activity': o['activity'],
                        'target': o['minutes'],
                        'blocks': [
                          {
                            'name': o['name'],
                            'target': o['minutes'] * 60,
                            'unit': 'seconds',
                            'repeat': 1,
                          },
                        ],
                      },
                    ),
                    child: const Text('Ajouter à mon calendrier'),
                  ),
                if (s?['seconds'] != null)
                  Text("Durée partagée · ${_time(s!['seconds'])}"),
                OutlinedButton(
                  onPressed: () => share(e, s?['seconds'] != null),
                  child: Text(
                    s?['seconds'] == null
                        ? 'Partager ma durée'
                        : 'Retirer ma durée',
                  ),
                ),
                TextButton(
                  onPressed: () => choose(e, null),
                  child: const Text('Retirer ma participation'),
                ),
              ] else if (upcoming)
                FilledButton(
                  onPressed: () => choose(e, index),
                  child: const Text('Choisir ma séance'),
                ),
            ],
          ),
        if (s != null && e['manager'] == true)
          ClubCard(
            'Participations · ${members.length}',
            children: [
              for (final member in members)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(member['name']),
                  subtitle: Text(
                    "${options[member['choice']]['name']} · ${member['seconds'] == null ? 'Durée privée' : _time(member['seconds'])}",
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> challenge([JsonMap? goal]) async {
    final form = <String, dynamic>{
      if (goal == null) ...{'activity': 'gravel', 'target': 20},
    };
    final ok = await _edit(
      context,
      goal == null ? 'Nouveau défi' : 'Proposer ma contribution',
      goal == null ? 'Créer le défi' : 'Confirmer la contribution',
      (refresh) {
        final label = _normal(form['label'] ?? '');
        final known =
            goal != null &&
            (goal['items'] as List).any((it) => _normal(it) == label);
        return goal == null
            ? [
                _text(form, 'title', 'Objectif commun'),
                _number(
                  form,
                  'target',
                  'Nombre de découvertes',
                  min: 1,
                  max: 500,
                ),
                _options<String>(
                  'Activité',
                  form['activity'],
                  _practices,
                  (a) => refresh(() => form['activity'] = a),
                ),
              ]
            : [
                Text(goal['title']),
                TextFormField(
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'Nom de la liaison ou du lieu',
                  ),
                  onChanged: (v) => refresh(() => form['label'] = v.trim()),
                  validator: (v) =>
                      v!.trim().isEmpty ? 'Précisez le lieu.' : null,
                ),
                if (label.isNotEmpty)
                  Text(
                    "Total prévu · ${goal['progress'] + (known ? 0 : 1)} sur ${goal['target']}${known ? ' · Déjà reconnu par le club' : ''}",
                  ),
                const Text(
                  'Le nom saisi rejoint la liste du club. Aucune position ni vitesse n’est transmise.',
                ),
              ];
      },
    );
    if (!ok || !mounted) return;
    await widget.submit({
      'action': goal == null ? 'challenge' : 'contribute',
      if (goal != null) 'id': goal['id'],
      ...form,
    });
  }

  Widget challenges() => ClubList(
    children: [
      ClubCard(
        'Défis coopératifs',
        icon: Icons.emoji_events_outlined,
        highlighted: true,
        children: [
          const Text(
            'Chacun peut participer. Un lieu reconnu par plusieurs membres ne compte qu’une fois pour le club.',
          ),
          if (widget.data['admin'] == true)
            FilledButton(
              onPressed: () => challenge(),
              child: const Text('Créer un défi'),
            ),
          if (goals.isEmpty)
            const Text('Le club n’a pas encore proposé de défi.'),
        ],
      ),
      for (final g in goals)
        ClubCard(
          g['title'],
          children: [
            Text(
              "${_activity(g['activity'])} · ${g['progress']} sur ${g['target']}",
            ),
            LinearProgressIndicator(
              borderRadius: BorderRadius.circular(9),
              minHeight: 8,
              value: (g['progress'] / g['target'] as double).clamp(0, 1),
            ),
            if (g['badge'] == true)
              Text(
                "🏅 Badge de participation · ${g['mine'].length} contribution(s)",
              ),
            if ((g['items'] as List).isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Découvertes du club'),
                children: [
                  for (final label in g['items'])
                    ListTile(title: Text(label), dense: true),
                ],
              ),
            OutlinedButton(
              onPressed: () => challenge(g),
              child: const Text('Proposer ma contribution'),
            ),
          ],
        ),
    ],
  );
}
