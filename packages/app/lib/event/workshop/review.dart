part of 'workshop_page.dart';

String _routeLabel(JsonMap r) =>
    '${_km(r['meters'])} · ${_min(_total(r))} dont ${_pauses(r)} min de pause';

String routeDifference(JsonMap original, JsonMap variant) {
  final pauses = (original['pauses'] as List? ?? []).cast<int>();
  final revised = (variant['pauses'] as List? ?? []).cast<int>();
  final stops = _rows(original['stops']);
  final remaining = _rows(variant['stops']);
  // A reordered stop is still a valid pause. Match each stop only once.
  final located =
      stops.length == pauses.length && remaining.length == revised.length;
  final available = <int>{
    for (final (i, minutes) in revised.indexed)
      if (minutes > 0) i,
  };
  final dropped = <String>[];
  for (final (index, minutes) in pauses.indexed) {
    if (minutes <= 0) continue;
    if (!located) {
      if (!available.contains(index)) dropped.add('passage ${index + 1}');
      continue;
    }
    final point = _point(stops[index]['point']);
    int? closest;
    var limit = 20.0;
    for (final i in available) {
      final distance = metersBetween(point, _point(remaining[i]['point']));
      if (distance <= limit) {
        limit = distance;
        closest = i;
      }
    }
    if (closest == null) {
      dropped.add(stops[index]['name']);
    } else {
      available.remove(closest);
    }
  }
  return [
    _diff(original['meters'], variant['meters'], 'm'),
    _diff(_total(original), _total(variant), 'min'),
    if (dropped.isNotEmpty)
      '${dropped.length} pause${dropped.length > 1 ? "s supprimées" : " supprimée"} (${dropped.join(", ")})',
    if (_pauses(variant) != _pauses(original))
      '${_diff(_pauses(original), _pauses(variant), "min")} de pause',
  ].join(' · ');
}

extension _Review on _WorkshopState {
  Future<void> _write({JsonMap? journey}) async {
    final origin = step;
    final edit = journey != null;
    final form = GlobalKey<FormState>();
    String text = '', km = '', pauses = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(edit ? 'Proposer une variante' : 'Commenter un passage'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                if (edit) Text(journey['name']),
                TextFormField(
                  autofocus: true,
                  maxLength: 600,
                  minLines: 2,
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: edit
                        ? 'Pourquoi ce changement ?'
                        : 'Commentaire',
                  ),
                  validator: (s) => s == null || s.trim().isEmpty
                      ? 'Ajoutez une explication.'
                      : null,
                  onChanged: (v) => text = v,
                ),
                if (edit)
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Pauses en minutes',
                      hintText: '0, 15, 0',
                      helperText: 'Facultatif. Une valeur par point du roadbook, départ et arrivée compris.',
                      helperMaxLines: 4,
                    ),
                    onChanged: (v) => pauses = v.trim(),
                    validator: (_) {
                      if (pauses.isEmpty) return null;
                      final values = pauses
                          .split(',')
                          .map((v) => int.tryParse(v.trim()))
                          .toList();
                      return values.length < 2 ||
                              values.length > 24 ||
                              values.any((p) => p == null || p < 0 || p > 180)
                          ? 'De 0 à 180 min par point.'
                          : null;
                    },
                  )
                else
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Au kilomètre (facultatif)',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (v) => km = v.trim().replaceAll(',', '.'),
                    validator: (_) {
                      final value = double.tryParse(km);
                      if (km.isEmpty) return null;
                      return value == null ||
                              !value.isFinite ||
                              value < 0 ||
                              value * 1000 >
                                  (origin['current']['meters'] ?? 5000000)
                          ? 'Point en dehors du parcours.'
                          : null;
                    },
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: Text(edit ? 'Proposer' : 'Commenter'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await widget.submit({
      'action': edit ? 'propose' : 'comment',
      'step': origin['id'],
      'text': text.trim(),
      if (edit) ...{
        'base': origin['base'],
        'journey': journey['id'],
        if (pauses.isNotEmpty)
          'pauses': pauses.split(',').map((v) => int.parse(v.trim())).toList(),
      },
      if (!edit && km.isNotEmpty) 'km': double.parse(km),
    });
    if (ok && mounted) {
      toast(
        edit
            ? 'Proposition enregistrée pour relecture.'
            : 'Commentaire ajouté.',
      );
      if (edit) {
        update(() {
          compare = null;
          alternate = true;
        });
      }
    }
  }

  Future<void> _chooseJourney() async {
    final selected = await showModalBottomSheet<JsonMap>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .82,
        child: _Library(load: widget.library),
      ),
    );
    if (mounted && selected != null) await _write(journey: selected);
  }

  Future<void> _action(JsonMap proposal, String action) async {
    final origin = step;
    final route = proposal['route'] as JsonMap;
    if (action == 'publish') {
      final accepted = await showGlassConfirmationDialog(
        context: context,
        title: 'Publier cette version ?',
        message:
            '${origin['name']} · ${routeDifference(current, route)}.\n\nLes ${origin['affected']} participants concernés devront actualiser leur copie. La version ${origin['version']} restera dans l’historique. Un plan B associé à cette étape devra être revérifié.',
        confirmLabel: 'Publier cette version',
      );
      if (!mounted || accepted != true) return;
    }
    final ok = await widget.submit({
      'action': action,
      'step': origin['id'],
      'base': origin['base'],
      if (action == 'restore') ...{
        'version': proposal['version'],
        'text': 'Reprise de la version ${proposal['version']}',
      } else
        'id': proposal['id'],
    });
    if (!ok || !mounted) return;
    if (action == 'publish' || action == 'restore') {
      update(() {
        alternate = false;
        compare = null;
        tab = action == 'restore' ? 'Contributions' : 'Historique';
      });
      toast(
        action == 'publish'
            ? 'Version publiée. Actualisez votre copie hors connexion.'
            : 'Version proposée pour relecture.',
      );
    }
  }

  void _gpx(int version) {
    final id = step['id'];
    readFile(() async {
      final bytes = await widget.bytes('$id/gpx?version=$version');
      if (!mounted) return;
      final path = await FilePicker.saveFile(
        fileName: 'HollyBike-${step["activity"]}-$id-v$version.gpx',
        bytes: bytes,
      );
      if (path != null) toast('GPX enregistré.');
    });
  }

  Widget review(bool history) {
    final title = step['name'];
    final base = step['base'];
    final people = _rows(data['members'])
        .where((m) => (step['reviewers'] as List? ?? []).contains(m['id']))
        .toList();
    final pending = variants
        .where(
          (v) =>
              v['base'] == base &&
              const {'approved', 'pending'}.contains(v['state']),
        )
        .length;
    final comments = _rows(step['comments']);
    final chosen = comparison;
    final route = chosen?['route'] as JsonMap?;
    final live = chosen?['base'] == base;
    final status = chosen?['state'];
    final isPast = status == 'history';
    final names = (step['groups'] as List? ?? []).join(', ');
    String label(JsonMap v) => v['state'] == 'history'
        ? 'Version ${v['version']}'
        : '${v['author']} · ${const {"pending": "À relire", "approved": "Approuvée", "published": "Publiée", "declined": "Écartée"}[v['state']] ?? "Proposition"}';
    return ClubList(
      children: [
        ClubCard(
          '$title · V${step['version']}',
          icon: Icons.route_outlined,
          highlighted: true,
          children: [
            Text('${_practice(step['activity'])} · ${_routeLabel(current)}'),
            _Preview(current, other: route, alternate: alternate),
            if (route != null) ...[
              Wrap(
                spacing: 8,
                children: [
                  for (final item in [false, true])
                    ChoiceChip(
                      label: Text(
                        !item
                            ? 'Actuel'
                            : isPast
                            ? 'Archive'
                            : 'Proposition',
                      ),
                      selected: item == alternate,
                      showCheckmark: false,
                      onSelected: (_) => update(() => alternate = item),
                    ),
                ],
              ),
              const Text(
                'Sélection en trait plein · autre tracé en pointillés',
              ),
            ],
            if (history)
              OutlinedButton.icon(
                icon: const Icon(Icons.download),
                label: Text('GPX · Version ${step['version']}'),
                onPressed: () => _gpx(step['version']),
              ),
          ],
        ),
        if (!history)
          ClubCard(
            'Relecture',
            icon: Icons.fact_check_outlined,
            children: [
              Text(
                step['reviewerName'] != null
                    ? 'Responsable · ${step['reviewerName']}'
                    : 'Aucun responsable désigné.',
              ),
              if (manager && editable)
                DropdownButtonFormField<int>(
                  key: ValueKey((step['id'], step['assignee'])),
                  initialValue: people.any((m) => m['id'] == step['assignee'])
                      ? step['assignee']
                      : 0,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Confier cette étape',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: 0,
                      child: Text('Sans attribution'),
                    ),
                    for (final m in people)
                      DropdownMenuItem(
                        value: m['id'] as int,
                        child: Text(m['name'], overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => widget.submit({
                    'action': 'assign',
                    'step': step['id'],
                    'member': v == 0 ? null : v,
                  }),
                ),
              if (editable)
                FilledButton.icon(
                  onPressed: _chooseJourney,
                  icon: const Icon(Icons.add_road),
                  label: const Text('Proposer une variante'),
                ),
              if (data['phase'] == 'Now')
                const Text(
                  'La sortie a démarré. Utilisez le plan B dans Groupe, à l’arrêt.',
                ),
            ],
          ),
        if (pending > 1)
          Text(
            '$pending propositions pour la même version. Comparez-les avant approbation.',
          ),
        if (chosen != null && route != null)
          ClubCard(
            history ? 'Comparer les versions' : 'Comparer les propositions',
            icon: Icons.compare_arrows,
            children: [
              DropdownButton<String>(
                value: chosen['key'],
                isExpanded: true,
                items: [
                  for (final v in variants)
                    DropdownMenuItem(
                      value: v['key'] as String,
                      child: Text(label(v), overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => update(() {
                  compare = v;
                  alternate = true;
                }),
              ),
              Text('${route['name']} · ${_date(chosen['at'], short: true)}'),
              if (chosen['text'] != null) Text(chosen['text']),
              Text(_routeLabel(route)),
              Text(
                routeDifference(current, route),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                '${step['affected']} personnes concernées${names.isEmpty ? "" : " · $names"}',
              ),
              if (!live && const {'pending', 'approved'}.contains(status))
                const Text(
                  'L’étape a changé. La proposition est conservée. Comparez-la puis déposez une nouvelle variante.',
                ),
              if (editable && manager && live && status == 'pending')
                FilledButton(
                  onPressed: () => _action(chosen, 'approve'),
                  child: const Text('Approuver la variante'),
                ),
              if (editable && manager && live && status == 'approved')
                FilledButton(
                  onPressed: () => _action(chosen, 'publish'),
                  child: const Text('Publier cette version'),
                ),
              if (manager &&
                  editable &&
                  const {'pending', 'approved'}.contains(status))
                TextButton(
                  onPressed: () => _action(chosen, 'decline'),
                  child: const Text('Écarter cette proposition'),
                ),
              if (isPast) ...[
                OutlinedButton(
                  onPressed: () => _gpx(chosen['version']),
                  child: const Text('Exporter cette version en GPX'),
                ),
                if (editable)
                  OutlinedButton(
                    onPressed: () => _action(chosen, 'restore'),
                    child: const Text('Proposer cette version en repli'),
                  ),
              ],
            ],
          )
        else if (history)
          const Text('Cette étape est encore dans sa première version.'),
        if (!history)
          ClubCard(
            'Commentaires · ${comments.length}',
            icon: Icons.forum_outlined,
            children: [
              if (editable)
                OutlinedButton(
                  onPressed: () => _write(),
                  child: const Text('Commenter un passage'),
                ),
              for (final c in comments.reversed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c['text']),
                  subtitle: Text(
                    '${c['author']} · ${_date(c['at'], short: true)}${c['km'] == null ? "" : " · km ${c['km']}"}',
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _Library extends StatefulWidget {
  final Future<JsonMap> Function(int) load;
  const _Library({required this.load});
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  int page = 0;
  late Future<JsonMap> request = widget.load(0);
  void go(int n) => setState(() {
    page = n;
    request = widget.load(n);
  });
  @override
  Widget build(BuildContext context) => SafeArea(
    child: FutureBuilder<JsonMap>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snapshot.data;
        if (data == null) {
          return Center(
            child: TextButton(
              onPressed: () => go(page),
              child: const Text('Réessayer'),
            ),
          );
        }
        final rows = _rows(data['data']);
        return ClubList(
          children: [
            Text(
              'Bibliothèque du club',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Text(
              'Choisissez un parcours de même pratique. Le responsable le comparera avant publication.',
            ),
            if (rows.isEmpty) const Text('Aucun parcours disponible.'),
            for (final j in rows)
              ListTile(
                title: Text(j['name'] ?? 'Parcours'),
                subtitle: j['file'] == null ? const Text('Sans tracé') : null,
                onTap: j['file'] == null
                    ? null
                    : () => Navigator.pop(context, j),
                trailing: const Icon(Icons.chevron_right),
              ),
            Wrap(
              children: [
                if (page > 0)
                  TextButton(
                    onPressed: () => go(page - 1),
                    child: const Text('Précédente'),
                  ),
                if (page + 1 < (data['total_page'] ?? 0))
                  TextButton(
                    onPressed: () => go(page + 1),
                    child: const Text('Suivante'),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
