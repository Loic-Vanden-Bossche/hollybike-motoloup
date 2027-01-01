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
      RideTabs(
        labels: const ['Séances du club', 'Défis', 'Récit de saison'],
        icons: const [
          Icons.groups_outlined,
          Icons.emoji_events_outlined,
          Icons.auto_stories_outlined,
        ],
        current: tab,
        onChanged: (t) => setState(() => tab = t),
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

  Future<String?> _sendDraft(JsonMap payload) async {
    if (!mounted) return 'La saison n’est plus disponible.';
    if (await widget.submit(payload)) return null;
    return 'Envoi non confirmé. Vérifiez la connexion puis réessayez.';
  }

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
    await _edit(
      context,
      'Séances du club',
      'Proposer les variantes',
      (refresh) => [
        _text(draft, 'title', 'Objectif commun', icon: Icons.flag_outlined),
        for (final (index, v) in options.indexed)
          EventPanel(
            key: ObjectKey(v),
            padding: const EdgeInsets.all(12),
            child: Column(
              spacing: 14,
              children: [
                EventSectionTitle(
                  'Variante ${index + 1} sur ${options.length}',
                ),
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
        if (options.length < 6)
          OutlinedButton(
            onPressed: () => refresh(() => options.add(base('gravel', ''))),
            child: const Text('Ajouter une variante'),
          ),
        const Text(
          'Les variantes sont verrouillées dès le premier choix d’un membre.',
        ),
      ],
      icon: Icons.groups_outlined,
      subtitle: e['name'],
      validate: () =>
          options.map((v) => _normal(v['name'])).toSet().length !=
              options.length
          ? 'Donnez un nom différent à chaque variante.'
          : null,
      save: () => _sendDraft({
        'action': 'plan',
        'event': e['id'],
        'revision': old?['revision'] ?? 0,
        ...draft,
        'options': options,
      }),
    );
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
    JsonMap payload(int? seconds) => {
      'action': 'share',
      'event': e['id'],
      'revision': s['revision'],
      'seconds': seconds,
    };
    if (remove) {
      final ok = await _confirm(
        context,
        'Retirer ma durée ?',
        'L’encadrant verra uniquement votre choix de séance.',
        'Retirer',
      );
      if (ok && mounted) await widget.submit(payload(null));
      return;
    }
    await _edit(
      context,
      'Partager ma durée',
      'Partager cette durée',
      (_) => [
        _number(form, 'minutes', 'Minutes effectuées', min: 1, max: 2880),
        const _SeasonDetail(
          Icons.lock_outline_rounded,
          'Seule cette durée sera communiquée à l’encadrant. Vos relevés de capteurs et votre ressenti restent privés.',
        ),
      ],
      icon: Icons.timer_outlined,
      subtitle: e['name'],
      save: () => _sendDraft(payload(form['minutes'] * 60)),
    );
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
            _SeasonDetail(Icons.schedule_rounded, _date(e['start'])),
            if (upcoming && e['manager'] == true && members.isEmpty)
              FilledButton(
                onPressed: () => prepare(e),
                child: Text(
                  s == null ? 'Préparer une séance' : 'Modifier les variantes',
                ),
              ),
            if (s != null)
              const _SeasonDetail(
                Icons.lock_outline_rounded,
                'L’encadrant voit votre choix de séance. Vous décidez si vous partagez votre durée.',
              ),
          ],
        ),
        for (final (index, o) in options.indexed)
          ClubCard(
            o['name'],
            highlighted: s?['choice'] == index,
            icon: s?['choice'] == index
                ? Icons.check_circle_outline
                : _activityIcon(o['activity']),
            children: [
              _SeasonDetail(
                Icons.schedule_rounded,
                "${_activity(o['activity'])} · ${o['minutes']} min",
              ),
              _SeasonDetail(Icons.backpack_outlined, "Matériel · ${o['gear']}"),
              _SeasonDetail(Icons.place_outlined, "Retour · ${o['meeting']}"),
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
                OutlinedButton(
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
    final created = await _edit(
      context,
      goal == null ? 'Nouveau défi' : 'Proposer ma contribution',
      goal == null ? 'Créer le défi' : 'Confirmer la contribution',
      (refresh) {
        if (goal == null) {
          return [
            _text(
              form,
              'title',
              'Objectif commun',
              hint: 'Ex. Les cols du Vercors',
              icon: Icons.flag_outlined,
            ),
            _options<String>(
              'Activité',
              form['activity'],
              _practices,
              (a) => refresh(() => form['activity'] = a),
              icon: _activityIcon(form['activity']),
            ),
            _DiscoveryTarget(initial: 20, onChanged: (n) => form['target'] = n),
            const _SeasonDetail(
              Icons.groups_outlined,
              'Un même lieu compte une seule fois, même si plusieurs membres le découvrent.',
            ),
          ];
        }
        final label = _normal(form['label'] ?? '');
        final known = (goal['items'] as List).any((it) => _normal(it) == label);
        return [
          TextFormField(
            maxLength: 100,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nom de la liaison ou du lieu',
              hintText: 'Ex. Col des Ayes',
              floatingLabelBehavior: FloatingLabelBehavior.always,
              prefixIcon: Icon(Icons.place_outlined, size: 21),
              counterText: '',
            ),
            onChanged: (v) => refresh(() => form['label'] = v.trim()),
            validator: (v) => v!.trim().isEmpty ? 'Précisez le lieu.' : null,
          ),
          _GoalProgress(
            progress: goal['progress'] + (known || label.isEmpty ? 0 : 1),
            target: goal['target'],
            preview: label.isNotEmpty,
          ),
          if (known && label.isNotEmpty)
            const _SeasonDetail(
              Icons.check_circle_outline_rounded,
              'Déjà reconnu par le club. Votre participation sera enregistrée sans ajouter de lieu.',
            ),
          const _SeasonDetail(
            Icons.lock_outline_rounded,
            'Seul le nom saisi rejoint la liste du club. Votre position et votre vitesse restent privées.',
          ),
        ];
      },
      icon: goal == null
          ? Icons.emoji_events_outlined
          : Icons.add_location_alt_outlined,
      subtitle: goal == null ? 'La saison du club' : goal['title'],
      save: () => _sendDraft({
        'action': goal == null ? 'challenge' : 'contribute',
        if (goal != null) 'id': goal['id'],
        ...form,
      }),
    );
    if (created) {
      notice(goal == null ? 'Défi créé' : 'Contribution enregistrée');
    }
  }

  Widget challenges() {
    final admin = widget.data['admin'] == true;
    final empty = goals.isEmpty;
    final theme = Theme.of(context);
    return ClubList(
      children: [
        EventPanel(
          padding: EdgeInsets.zero,
          highlighted: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (empty)
                AspectRatio(
                  aspectRatio: 2.45,
                  child: CustomPaint(
                    painter: _ChallengeSummit(theme.colorScheme),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Row(
                      spacing: 12,
                      children: [
                        const RideIconTile(
                          Icons.emoji_events_outlined,
                          highlighted: true,
                        ),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'Défis coopératifs',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (empty)
                      Text(
                        admin
                            ? 'Lancez le premier défi du club. Choisissez une activité et le nombre de lieux à découvrir ensemble.'
                            : 'Le club n’a pas encore proposé de défi. Dès qu’un défi sera lancé, vous pourrez y ajouter vos découvertes.',
                      ),
                    if (!empty && !admin)
                      const Text(
                        'Proposez vos découvertes. Chaque lieu compte une seule fois pour le club.',
                      ),
                    if (admin)
                      FilledButton.icon(
                        onPressed: () => challenge(),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Créer un défi'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (empty)
          const ClubCard(
            'Comment participer ?',
            children: [
              _SeasonDetail(
                Icons.add_location_alt_outlined,
                'Après une sortie, ajoutez le nom d’un lieu ou d’une liaison.',
              ),
              _SeasonDetail(
                Icons.groups_outlined,
                'Chaque lieu fait avancer le club une seule fois.',
              ),
              _SeasonDetail(
                Icons.workspace_premium_outlined,
                'Même si le lieu est déjà connu, vous gagnez votre badge de participation.',
              ),
            ],
          ),
        for (final g in goals)
          ClubCard(
            g['title'],
            icon: _activityIcon(g['activity']),
            children: [
              Text(
                _activity(g['activity']),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.secondary,
                ),
              ),
              _GoalProgress(progress: g['progress'], target: g['target']),
              if (g['badge'] == true)
                _SeasonDetail(
                  Icons.workspace_premium_outlined,
                  "Badge de participation · ${g['mine'].length} ${g['mine'].length > 1 ? 'contributions' : 'contribution'}",
                ),
              if ((g['items'] as List).isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Découvertes du club'),
                  children: [
                    for (final label in g['items'])
                      ListTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(label),
                        dense: true,
                      ),
                  ],
                ),
              OutlinedButton.icon(
                onPressed: () => challenge(g),
                icon: const Icon(Icons.add_location_alt_outlined),
                label: const Text(
                  'Proposer ma contribution',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
      ],
    );
  }
}
