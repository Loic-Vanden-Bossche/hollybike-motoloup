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
      proof = null;
      keys.removeWhere(
        (key) => !assets.any((a) => a['key'] == key && a['allowed'] == true),
      );
      chapters.removeWhere((id) => !finished.any((e) => e['id'] == id));
    }
  }

  void change(VoidCallback action) => setState(() {
    proof = null;
    issue = null;
    action();
  });
  Future<void> consent(JsonMap asset, bool grant) async {
    if (grant &&
        !await _confirm(
          context,
          'Autoriser cet élément ?',
          "${asset['label']} pourra figurer dans les livres de saison des inscrits à cette sortie. Un retrait ne supprime pas les fichiers déjà diffusés.",
          'Autoriser',
        )) {
      return;
    }
    if (!mounted) return;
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
    final revision = proof?['revision'];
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
      if (!mounted) return;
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
      proof = null;
      issue = e.response?.statusCode == 409
          ? 'Les accords ou les contenus ont changé. Actualisez puis refaites l’aperçu.'
          : 'Montage indisponible. Réduisez la sélection ou vérifiez votre connexion.';
    } catch (_) {
      proof = null;
      issue = 'Export interrompu. Vérifiez la sélection avant de réessayer.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget picture(JsonMap a) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: Image.network(
      a['url'],
      cacheWidth: 560,
      height: 142,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const Text('Photo indisponible'),
    ),
  );
  Widget assetTile(JsonMap a, bool own) {
    final allowed = a['allowed'] == true, key = a['key'] as String;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (a['url'] != null) picture(a),
        if (own)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(a['label']),
            value: allowed,
            subtitle: Text(allowed ? 'Accord donné' : 'Non autorisé'),
            onChanged: (v) => consent(a, v),
          )
        else
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(a['label']),
            value: keys.contains(key),
            onChanged: keys.length >= 32 && !keys.contains(key)
                ? null
                : (v) => change(() {
                    if (v!) {
                      keys.add(key);
                    } else {
                      keys.remove(key);
                    }
                  }),
          ),
      ],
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
    final included = assets.where((a) => chapters.contains(a['event']));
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
                years.containsKey(year) ? year! : years.keys.first,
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
              const _SeasonFact(
                Icons.lock_outline_rounded,
                'Le livre HTML imprimable est réservé aux inscrits communs aux sorties choisies. Vos mesures sportives en sont exclues. Un retrait ne supprime pas les fichiers déjà diffusés.',
              ),
              Text(
                'Chapitres · ${chapters.length}/12',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Cochez les sorties dans l’ordre de lecture souhaité.',
              ),
              for (final e in list)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e['name']),
                  subtitle: Text(
                    [
                      if (chapters.contains(e['id']))
                        "Chapitre ${chapters.toList().indexOf(e['id']) + 1}",
                      _date(e['start'], day: true),
                    ].join(' · '),
                  ),
                  value: chapters.contains(e['id']),
                  onChanged:
                      chapters.length >= 12 && !chapters.contains(e['id'])
                      ? null
                      : (v) => change(() {
                          if (v!) {
                            chapters.add(e['id']);
                          } else {
                            chapters.remove(e['id']);
                            keys.removeAll(
                              assets
                                  .where((a) => a['event'] == e['id'])
                                  .map((a) => a['key'] as String),
                            );
                          }
                        }),
                ),
            ],
          ),
          for (final e in list)
            if (assets.any((a) => a['mine'] == true && a['event'] == e['id']))
              ClubCard(
                'Mes accords · ${e['name']}',
                icon: Icons.verified_user_outlined,
                children: [
                  const Text(
                    'Autorisez ou retirez chaque élément indépendamment. Autoriser ne sélectionne rien pour le montage.',
                  ),
                  ExpansionTile(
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
            for (final (kind, label) in const [
              ('photo', 'Photos'),
              ('track', 'Traces'),
              ('credit', 'Crédits'),
            ])
              ClubCard(
                label,
                icon: switch (kind) {
                  'photo' => Icons.photo_library_outlined,
                  'track' => Icons.route_outlined,
                  _ => Icons.people_outline_rounded,
                },
                children: [
                  if (!included.any(
                    (a) => a['kind'] == kind && a['allowed'] == true,
                  ))
                    const Text('Aucun élément autorisé.'),
                  for (final e in list)
                    if (chapters.contains(e['id']) &&
                        included.any(
                          (a) =>
                              a['event'] == e['id'] &&
                              a['kind'] == kind &&
                              a['allowed'] == true,
                        ))
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(e['name']),
                        children: [
                          for (final a in included)
                            if (a['kind'] == kind &&
                                a['event'] == e['id'] &&
                                a['allowed'] == true)
                              assetTile(a, false),
                        ],
                      ),
                ],
              ),
            if (_list(widget.data['challenges']).isNotEmpty)
              ClubCard(
                'Accomplissements du club',
                children: [
                  for (final g in _list(widget.data['challenges']))
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: goals.contains(g['id']),
                      title: Text(
                        "${g['title']} · ${g['progress']} sur ${g['target']}",
                      ),
                      onChanged: goals.length >= 12 && !goals.contains(g['id'])
                          ? null
                          : (v) => change(() {
                              if (v!) {
                                goals.add(g['id']);
                              } else {
                                goals.remove(g['id']);
                              }
                            }),
                    ),
                ],
              ),
            if (busy) const LinearProgressIndicator(),
            if (issue != null)
              Text(
                issue!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              onPressed: title.text.trim().isEmpty
                  ? null
                  : () => generate(false),
              child: const Text('Prévisualiser le montage'),
            ),
            if (proof != null)
              ClubCard(
                title.text,
                icon: Icons.menu_book,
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
                  FilledButton(
                    onPressed: () => generate(true),
                    child: const Text('Exporter le livre'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
