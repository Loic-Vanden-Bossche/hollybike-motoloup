part of 'season.dart';

class _Book extends StatefulWidget {
  final JsonMap data;
  final int? event;
  final ClubSubmit submit;
  final ClubRequest request;
  const _Book({
    required this.data,
    required this.submit,
    required this.request,
    required this.event,
  });
  @override
  State<_Book> createState() => _BookState();
}

class _BookState extends State<_Book> {
  final Set<int> chapters = {}, goals = {};
  final Set<String> keys = {};
  List<JsonMap> get finished =>
      _list(widget.data['events'])
          .where((e) => e['phase'] == 'Finished')
          .toList();
  List<JsonMap> get assets => _list(widget.data['assets']);
  final title = TextEditingController();
  int? year;
  bool busy = false;
  int _revision = 0;
  final _result = GlobalKey();
  String? issue;
  JsonMap? proof;
  @override
  void initState() {
    super.initState();
    final selected = finished.where((e) => e['id'] == widget.event).firstOrNull;
    final start = selected ?? finished.firstOrNull;
    if (start != null) year = edition(start);
    if (selected != null) chapters.add(selected['id']);
    title.text = 'Notre saison ${year ?? ''}';
  }

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  int edition(JsonMap event) =>
      DateTime.fromMillisecondsSinceEpoch(event['start']).year;
  @override
  void didUpdateWidget(_Book old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) {
      _revision++;
      proof = null;
      issue = null;
      if (!finished.any((e) => edition(e) == year)) {
        year = finished.isEmpty ? null : edition(finished.first);
        title.text = 'Notre saison ${year ?? ''}';
        goals.clear();
      }
      chapters.removeWhere(
        (id) => !finished.any((e) => e['id'] == id && edition(e) == year),
      );
      keys.removeWhere(
        (key) => !assets.any(
          (a) =>
              a['key'] == key &&
              a['allowed'] == true &&
              chapters.contains(a['event']),
        ),
      );
      goals.removeWhere(
        (id) => !_list(widget.data['challenges']).any((g) => g['id'] == id),
      );
    }
  }

  void change(VoidCallback action) => setState(() {
    _revision++;
    proof = null;
    issue = null;
    action();
  });
  Future<void> consent(JsonMap asset, bool grant) async {
    final initial = _revision;
    if (grant &&
        !await _confirm(
          context,
          'Autoriser cet élément ?',
          "${asset['label']} pourra figurer dans les livres de saison des inscrits à cette sortie. Un retrait ne supprime pas les fichiers déjà diffusés.",
          'Autoriser',
        )) {
      return;
    }
    if (!mounted || initial != _revision) return;
    change(() {
      keys.remove(asset['key']);
    });
    await widget.submit({
      'action': 'consent',
      'key': asset['key'],
      'allowed': grant,
    });
  }

  Future<void> generate(bool export) async {
    if (busy || chapters.isEmpty || title.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    final initial = _revision;
    final revision = proof?['revision'];
    if (export && revision == null) return;
    final request = <String, dynamic>{
      'action': export ? 'export' : 'preview',
      'title': title.text.trim(),
      'events': chapters.toList(),
      'keys': keys.toList(),
      'challenges': goals.toList(),
      if (export) 'revision': revision,
    };
    setState(() {
      issue = null;
      busy = true;
    });
    try {
      final result = await widget.request(request);
      if (!mounted || initial != _revision) return;
      if (export) {
        // A refresh while the server is rendering also invalidates the local preview.
        if (proof?['revision'] != revision) return;
        final path = await FilePicker.saveFile(
          fileName: 'HollyBike-saison-$year.html',
          bytes: utf8.encode(result['html']),
        );
        if (mounted && path != null) {
          _notice(context, 'Livre de saison enregistré.');
        }
      } else if ((result['missing'] as List).isNotEmpty) {
        proof = null;
        keys.removeAll((result['missing'] as List).cast<String>());
        issue = 'Des éléments ne sont plus disponibles. Ils ont été retirés. Vérifiez le montage à nouveau.';
      } else {
        proof = result;
      }
    } on DioException catch (e) {
      if (!mounted || initial != _revision) return;
      proof = null;
      issue = e.response?.statusCode == 409
          ? 'Les accords ou les contenus ont changé. Actualisez puis refaites l’aperçu.'
          : 'Montage indisponible. Réduisez la sélection ou vérifiez votre connexion.';
    } catch (_) {
      if (!mounted || initial != _revision) return;
      proof = null;
      issue = 'Export interrompu. Vérifiez la sélection avant de réessayer.';
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (!export || issue != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final target = _result.currentContext;
            if (mounted && target != null) {
              Scrollable.ensureVisible(target, alignment: .1);
            }
          });
        }
      }
    }
  }

  Widget picture(JsonMap a) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: Image.network(
      a['url'],
      cacheWidth: 560,
      height: 142,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) =>
          const _SeasonFact(Icons.broken_image_outlined, 'Photo indisponible'),
    ),
  );
  Widget _choice({
    required String label,
    required bool selected,
    required bool atLimit,
    required ValueChanged<bool> select,
    String? detail,
  }) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Material(
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      color: selected ? c.secondary.withValues(alpha: .12) : c.primary,
      child: CheckboxListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: c.secondary,
        checkColor: c.onSecondary,
        title: Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            color: selected ? c.secondary : c.onPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: detail == null ? null : Text(detail),
        value: selected,
        onChanged: atLimit && !selected ? null : (v) => select(v!),
      ),
    );
  }

  Widget assetTile(JsonMap a, bool own) {
    final allowed = a['allowed'] == true, key = a['key'] as String;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        spacing: 6,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (a['url'] != null) picture(a),
          if (own)
            Material(
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              color: Theme.of(context).colorScheme.primary,
              child: RideSwitch(
                title: Text(a['label']),
                value: allowed,
                subtitle: Text(allowed ? 'Accord donné' : 'Non autorisé'),
                onChanged: (v) => consent(a, v),
              ),
            )
          else
            _choice(
              label: a['label'],
              selected: keys.contains(key),
              atLimit: keys.length >= 32,
              select: (v) => change(() {
                if (v) {
                  keys.add(key);
                } else {
                  keys.remove(key);
                }
              }),
            ),
        ],
      ),
    );
  }

  Widget _chapter(JsonMap e) {
    final id = e['id'] as int;
    final index = chapters.toList().indexOf(id);
    return _choice(
      label: e['name'],
      detail: [
        if (index >= 0) 'Chapitre ${index + 1}',
        _date(e['start'], day: true),
      ].join(' · '),
      selected: index >= 0,
      atLimit: chapters.length >= 12,
      select: (selected) => change(() {
        if (selected) {
          chapters.add(id);
        } else {
          chapters.remove(id);
          keys.removeAll(
            assets
                .where((a) => a['event'] == id)
                .map((a) => a['key'] as String),
          );
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final years = {
      for (final e in finished) edition(e): 'Saison ${edition(e)}',
    };
    if (finished.isEmpty) {
      return const ClubList(
        children: [
          ClubCard(
            'Récit de saison',
            icon: Icons.auto_stories_outlined,
            highlighted: true,
            children: [
              Text(
                'Les sorties terminées auxquelles vous avez participé pourront devenir des chapitres.',
              ),
            ],
          ),
        ],
      );
    }
    final list = finished
        .where((e) => edition(e) == year)
        .toList()
        .reversed
        .toList();
    final included = assets
        .where((a) => chapters.contains(a['event']) && a['allowed'] == true)
        .toList();
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return AbsorbPointer(
      absorbing: busy,
      child: ClubList(
        children: [
          ClubCard(
            'Récit de saison',
            icon: Icons.auto_stories_outlined,
            highlighted: true,
            children: [
              _options<int>(
                'Édition',
                year!,
                years,
                (value) => change(() {
                  year = value;
                  keys.clear();
                  chapters.clear();
                  goals.clear();
                  title.text = 'Notre saison $year';
                }),
                icon: Icons.event_outlined,
              ),
              TextField(
                controller: title,
                maxLength: 100,
                minLines: 1,
                maxLines: 3,
                keyboardType: TextInputType.text,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Titre du livre',
                  prefixIcon: Icon(Icons.edit_outlined, size: 21),
                ),
                onChanged: (_) => change(() {}),
              ),
              if (title.text.trim().isEmpty)
                Text(
                  'Indiquez un titre pour prévisualiser le livre.',
                  style: TextStyle(color: c.error),
                ),
              const _SeasonFact(
                Icons.lock_outline_rounded,
                'Livre HTML imprimable réservé aux inscrits communs aux sorties choisies. Vos mesures sportives sont exclues.',
              ),
            ],
          ),
          ClubCard(
            'Chapitres · ${chapters.length}/12',
            icon: Icons.format_list_numbered_rounded,
            children: [
              Text(
                chapters.length == 12
                    ? 'Décochez une sortie pour en choisir une autre.'
                    : 'Cochez les sorties dans l’ordre de lecture.',
              ),
              for (final e in list) _chapter(e),
            ],
          ),
          for (final e in list)
            if (assets.any((a) => a['mine'] == true && a['event'] == e['id']))
              ClubCard(
                'Mes accords · ${e['name']}',
                key: ValueKey(('consent', e['id'])),
                icon: Icons.verified_user_outlined,
                children: [
                  const Text(
                    'Un accord ne sélectionne rien pour le montage. Son retrait ne supprime pas les fichiers déjà diffusés.',
                  ),
                  ExpansionTile(
                    key: PageStorageKey(('agreements', e['id'])),
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Gérer mes accords'),
                    children: [
                      for (final a in assets)
                        if (a['mine'] == true && a['event'] == e['id'])
                          assetTile(a, true),
                    ],
                  ),
                ],
              ),
          if (chapters.isNotEmpty) ...[
            ClubCard(
              'Contenu · ${keys.length}/32',
              icon: Icons.collections_outlined,
              children: [
                if (included.isEmpty)
                  const Text(
                    'Aucun élément autorisé. Vous pouvez prévisualiser les chapitres seuls.',
                  )
                else ...[
                  Text(
                    keys.length == 32
                        ? 'Décochez un élément pour en choisir un autre.'
                        : 'Choisissez les photos, traces et crédits autorisés.',
                  ),
                  for (final (kind, label) in const [
                    ('photo', 'Photos'),
                    ('track', 'Traces'),
                    ('credit', 'Crédits'),
                  ])
                    if (included.any((a) => a['kind'] == kind)) ...[
                      Text(
                        label,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: c.secondary,
                        ),
                      ),
                      for (final e in list)
                        if (included.any(
                          (a) => a['kind'] == kind && a['event'] == e['id'],
                        ))
                          ExpansionTile(
                            key: PageStorageKey((kind, e['id'])),
                            tilePadding: EdgeInsets.zero,
                            title: Text(e['name']),
                            children: [
                              for (final a in included)
                                if (a['kind'] == kind && a['event'] == e['id'])
                                  assetTile(a, false),
                            ],
                          ),
                    ],
                ],
              ],
            ),
            if (_list(widget.data['challenges']).isNotEmpty)
              ClubCard(
                'Accomplissements du club',
                children: [
                  for (final g in _list(widget.data['challenges']))
                    _choice(
                      selected: goals.contains(g['id']),
                      label: g['title'],
                      detail: "${g['progress']} sur ${g['target']}",
                      atLimit: goals.length >= 12,
                      select: (v) => change(() {
                        if (v) {
                          goals.add(g['id']);
                        } else {
                          goals.remove(g['id']);
                        }
                      }),
                    ),
                ],
              ),
            KeyedSubtree(
              key: _result,
              child: proof == null
                  ? Column(
                      spacing: 10,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (issue != null)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              issue!,
                              style: TextStyle(color: c.error),
                            ),
                          ),
                        if (busy) const LinearProgressIndicator(),
                        FilledButton.icon(
                          onPressed: busy || title.text.trim().isEmpty
                              ? null
                              : () => generate(false),
                          icon: const Icon(Icons.visibility_outlined),
                          label: const Text(
                            'Prévisualiser le montage',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    )
                  : ClubCard(
                      title.text.trim(),
                      icon: Icons.menu_book,
                      highlighted: true,
                      children: [
                        for (final id in chapters) ...[
                          Text(
                            list.firstWhere((e) => e['id'] == id)['name'],
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          for (final a in _list(proof!['assets']))
                            if (a['event'] == id)
                              if (a['kind'] == 'photo')
                                picture(a)
                              else if (a['kind'] == 'track')
                                _track([
                                  for (final line in a['lines'])
                                    [
                                      for (final p in line)
                                        [
                                          (p[0] as num).toDouble(),
                                          (p[1] as num).toDouble(),
                                        ],
                                    ],
                                ])
                              else
                                Text("Avec ${a['label']}"),
                        ],
                        for (final g in _list(widget.data['challenges']))
                          if (goals.contains(g['id']))
                            Text(
                              "${g['title']} · ${g['progress']} sur ${g['target']}",
                            ),
                        const Text(
                          'Livre HTML · pour les inscrits communs. Les accords seront de nouveau vérifiés avant l’enregistrement.',
                        ),
                        if (busy) const LinearProgressIndicator(),
                        FilledButton.icon(
                          onPressed: busy ? null : () => generate(true),
                          icon: const Icon(Icons.file_download_outlined),
                          label: const Text(
                            'Exporter le livre',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
