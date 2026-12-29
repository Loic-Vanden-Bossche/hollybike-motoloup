part of 'grand_trip.dart';

Future<void> openSoloVoyage(
  BuildContext context, {
  Logbook? book,
  RiderAtlas? atlas,
  String? file,
  String activity = 'road',
}) => openClubPage(
  context,
  (api) => EventWorkspace(
    title: 'Préparer les journées',
    body: ClubList(
      children: [
        TripSplitter(
          preview: api.at('/voyage/split'),
          atlas: atlas,
          book: book,
          file: file,
          activity: activity,
        ),
      ],
    ),
  ),
);

List<List<double>> _points(Object? raw) => [
  for (final p in (raw as List))
    [
      (p[0] as num).toDouble(),
      (p[1] as num).toDouble(),
      if ((p as List).length > 2 && p[2] is num) (p[2] as num).toDouble(),
    ],
];

List<List<List<double>>> _lines(String raw) {
  final root = jsonDecode(raw) as JsonMap;
  final list = root['type'] == 'FeatureCollection'
      ? rows(root, 'features')
      : [root];
  return [
    for (final item in list)
      if ((item['geometry'] ?? item) case final JsonMap g)
        if (g['type'] == 'LineString')
          _points(g['coordinates'])
        else if (g['type'] == 'MultiLineString')
          for (final l in g['coordinates']) _points(l),
  ];
}

Future<List<List<List<double>>>> _source(String? url) async {
  if (url != null) {
    final files = PublicFiles();
    try {
      final bytes = await files.read(Uri.parse(url), 10 * 1024 * 1024);
      return await Isolate.run(() => _lines(utf8.decode(bytes)));
    } finally {
      files.close();
    }
  }
  final file = await getJourneyFile();
  if (file == null) return [];
  return await Isolate.run(() async {
    if (await file.length() > 12 * 1024 * 1024) {
      throw const FormatException('GPX de 12 Mo maximum.');
    }
    final parts = parseCycleGpx(
      await file.readAsString(),
      const CycleProfile(activity: 'road'),
    );
    return [
      for (final part in parts)
        [
          for (final (i, p) in part.path.indexed)
            <double>[p[0], p[1], ?part.heights[i]],
        ],
    ];
  });
}

Widget _route(List<JsonMap> stages) {
  final lines = [for (final stage in stages) _points(stage['line'])]
    ..removeWhere((l) => l.length < 2);
  if (lines.isEmpty) return const SizedBox.shrink();
  return ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: SizedBox(
      height: 176,
      child: RoutePreview(
        lines: lines,
        cacheOnly: true,
        markers: [for (final l in lines.take(lines.length - 1)) l.last],
      ),
    ),
  );
}

String _stageSummary(JsonMap stage) => [
  _km(stage['meters']),
  stage['ascent'] == null ? 'D+ inconnu' : "${stage['ascent']} m D+",
  _duration(stage['minutes']),
].join(' · ');

class TripSplitter extends StatefulWidget {
  final ClubRequest preview;
  final ClubSubmit? apply;
  final JsonMap? group;
  final String? file;
  final String activity;
  final RiderAtlas? atlas;
  final Logbook? book;
  final bool enabled;
  const TripSplitter({
    super.key,
    required this.preview,
    this.apply,
    this.group,
    this.activity = 'road',
    this.enabled = true,
    this.file,
    this.atlas,
    this.book,
  });
  @override
  State<TripSplitter> createState() => _SplitterState();
}

class _SplitterState extends State<TripSplitter> {
  JsonMap get group => widget.group ?? const {};
  bool get solo => widget.group == null;
  List<JsonMap> get days => rows(group, 'days');
  List<JsonMap> get routes => rows(group, 'steps');
  late List<JsonMap> stages = rows(group, 'stages');
  List<JsonMap> before = [];
  List<List<double>> points = [];
  String? source;
  late String activity = widget.activity;
  JsonMap? input;
  bool busy = false;
  String? error;

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => error = _issue(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load({String? url, bool journal = false}) => run(() async {
    String name = url == null ? 'GPX' : 'Parcours du club';
    String mode = widget.activity;
    final List<List<List<double>>> lines;
    if (journal) {
      final choices = widget.book!.records
          .where((r) => widget.atlas!.traces[r.id]?.isNotEmpty == true)
          .toList();
      if (choices.isEmpty) {
        throw const FormatException('Aucune trace disponible dans le carnet.');
      }
      var choice = choices.first;
      if (!await _sheet(
            context,
            'Depuis mon carnet',
            'Ouvrir la trace',
            (refresh) => [
              _select<int>(
                'Activité',
                choice.id,
                {
                  for (final r in choices)
                    r.id: "${tripDate(r.date)} · ${r.label}",
                },
                (v) => refresh(
                  () => choice = choices.firstWhere((r) => r.id == v),
                ),
              ),
            ],
            hint: 'Le carnet fournit un aperçu simplifié, sans altitude. Préférez un GPX avec altitudes pour estimer les montées.',
          ) ||
          !mounted) {
        return;
      }
      lines = [
        for (final line in widget.atlas!.traces[choice.id]!)
          [
            for (final p in line) [p.$1, p.$2],
          ],
      ];
      name = choice.label;
      mode = choice.activity;
    } else {
      lines = await _source(url);
    }
    if (!mounted || lines.isEmpty) return;
    int index = 0;
    if (lines.length > 1) {
      if (!await _sheet(
            context,
            'Choisir le tronçon',
            'Utiliser ce tronçon',
            (refresh) => [
              _select<int>('Tronçon', index, {
                for (final (i, line) in lines.indexed)
                  i: 'Tronçon ${i + 1} · ${line.length} points',
              }, (v) => refresh(() => index = v)),
              _route([
                {'line': lines[index]},
              ]),
            ],
            hint: 'Les coupures ne sont pas reliées.',
          ) ||
          !mounted) {
        return;
      }
    }
    final line = lines[index];
    if (line.length < 2 || line.length > 30000) {
      throw const FormatException(
        'Choisissez un tronçon de 2 à 30 000 points.',
      );
    }
    if (line.any(
      (p) =>
          !p[0].isFinite ||
          p[0].abs() > 180 ||
          !p[1].isFinite ||
          p[1].abs() > 85,
    )) {
      throw const FormatException('Coordonnées hors limites.');
    }
    setState(() {
      activity = mode;
      points = line;
      source = name;
      input = null;
      stages = [];
    });
  });

  Future<void> calculate(JsonMap options) => run(() async {
    final result = await widget.preview(
      solo
          ? options
          : {'action': 'split', 'revision': group['revision'], ...options},
    );
    if (!mounted) return;
    setState(() {
      before = stages;
      stages = rows(result, 'stages');
      input = options;
    });
  });

  JsonMap? get settings => solo ? input : input?['split'];

  Future<void> split() async {
    final old = settings;
    final selected =
        routes
            .where(
              (r) => r['id'] == (input?['step'] ?? stages.firstOrNull?['step']),
            )
            .firstOrNull ??
        routes.firstOrNull;
    final form = <String, dynamic>{
      'minutes': old?['minutes'] ?? 300,
      'load': old?['load'] ?? 0,
      'count': solo ? (old?['count'] ?? 3) : days.length,
      'step': selected?['id'],
      'activity': old?['activity'] ?? selected?['activity'] ?? activity,
      if (old?['range'] != null) 'km': old!['range'] / 1000,
    };
    if (!await _sheet(
          context,
          'Répartir sur plusieurs jours',
          'Calculer les journées',
          (refresh) => [
            if (solo) ...[
              _select<String>(
                'Pratique',
                form['activity'],
                _activities,
                (v) => refresh(() => form['activity'] = v),
              ),
              _number(form, 'count', 'Nombre de jours', min: 1, max: 60),
            ] else ...[
              _select<int>(
                'Longue trace du voyage',
                form['step'],
                {for (final r in routes) r['id']: r['name']},
                (v) => refresh(() {
                  form['step'] = v;
                  form['activity'] = routes.firstWhere(
                    (r) => r['id'] == v,
                  )['activity'];
                }),
              ),
              Text(
                "${days.length} journées · ${_activities[form['activity']]}",
              ),
            ],
            _number(
              form,
              'minutes',
              'Temps par jour (min)',
              min: 10,
              max: 1440,
            ),
            _number(form, 'load', 'Chargement (kg)', decimal: true, max: 150),
            _number(
              form,
              'km',
              'Autonomie (km, facultatif)',
              decimal: true,
              optional: true,
              min: .001,
              max: 5000,
            ),
            Text(
              solo
                  ? 'En calculant, vous envoyez ce tronçon (coordonnées et altitudes) au serveur HollyBike pour cette simulation privée. Il ne sera pas publié au club.'
                  : 'Le calcul utilise les jours déjà créés. Les repas et les réservations ne seront pas déplacés.',
            ),
          ],
        ) ||
        !mounted) {
      return;
    }
    final km = form.remove('km') as num?;
    final step = form.remove('step');
    form['points'] = points;
    form['stops'] = <int>[];
    if (km != null) form['range'] = (km * 1000).round();
    await calculate(solo ? form : {'step': step, 'split': form});
  }

  Future<void> shift(int index) async {
    final s = stages[index];
    final min = (s['start'] + 1) / 1000,
        max = (stages[index + 1]['end'] - 1) / 1000;
    final form = <String, dynamic>{'km': s['end'] / 1000};
    if (!await _sheet(
          context,
          'Déplacer la halte',
          'Recalculer les journées',
          (refresh) => [
            _number(
              form,
              'km',
              'Kilomètre depuis le départ',
              min: min,
              max: max,
              decimal: true,
            ),
            Text(
              "Entre ${_km(s['start'])} et ${_km(stages[index + 1]['end'])} depuis le début du voyage. Vérifiez les nuits et les repas des deux journées avant validation.",
            ),
          ],
        ) ||
        !mounted) {
      return;
    }
    final stops = stages
        .take(stages.length - 1)
        .map<int>((e) => e['end'])
        .toList();
    stops[index] = (form['km'] * 1000).round();
    final options = {...settings!, 'stops': stops};
    await calculate(solo ? options : {...input!, 'split': options});
  }

  Future<void> apply() async {
    final changed = <dynamic>{
      for (final s in stages) ...(s['changes'] as List),
    };
    if (await confirmClub(
          context,
          'Enregistrer le découpage ?',
          [
            'Les participants verront le nouveau découpage. Les hébergements, repas et horaires réservés restent inchangés.',
            if (changed.isNotEmpty) "À revoir · ${changed.join(', ')}",
          ].join('\n'),
          'Enregistrer',
        ) &&
        mounted) {
      if (await widget.apply!(input!) && mounted) {
        _notice(context, 'Découpage enregistré.');
      }
    }
  }

  Widget card(int i, JsonMap stage) {
    final d = days.where((d) => d['id'] == stage['day']).firstOrNull;
    final previous = before.where((s) => s['day'] == stage['day']).firstOrNull;
    final nights = {
      if (d != null)
        for (final b in rows(d, 'bookings'))
          if (b['kind'] == 'stay') b['name'],
      for (final s in rows(group, 'services'))
        if (s['kind'] == 'stay' && s['day'] == stage['day']) s['name'],
      for (final l in rows(group, 'lodgings'))
        if (l['day'] == stage['day']) l['name'],
    };
    final point = (stage['line'] as List).last;
    return ClubCard(
      "Jour ${i + 1}${d == null ? '' : ' · ${tripLabel(d['date'])}'}",
      children: [
        Text(
          _stageSummary(stage),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text("${_km(stage['start'])} → ${_km(stage['end'])}"),
        if (previous != null && previous['meters'] != stage['meters'])
          Text("Avant · ${_stageSummary(previous)}"),
        if (i < stages.length - 1)
          Text(
            nights.isEmpty
                ? "Halte · ${point[1].toStringAsFixed(4)}, ${point[0].toStringAsFixed(4)}"
                : "Nuit · ${nights.join(', ')}",
          ),
        if (stage['overTime'] == true || stage['overRange'] == true)
          Text(
            [
              if (stage['overTime'] == true) 'Temps dépassé',
              if (stage['overRange'] == true) 'Autonomie insuffisante',
            ].join(' · '),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (input != null && (stage['changes'] as List).isNotEmpty)
          Text("À revoir · ${stage['changes'].join(', ')}"),
        if (input != null && i < stages.length - 1)
          TextButton.icon(
            onPressed: busy ? null : () => shift(i),
            icon: const Icon(Icons.edit_location_alt_outlined),
            label: const Text('Déplacer la halte'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      ClubCard(
        'Préparer les journées',
        icon: Icons.route_outlined,
        highlighted: true,
        children: [
          if (stages.isNotEmpty)
            _route(stages)
          else if (points.isNotEmpty)
            _route([
              {'line': points},
            ]),
          if (source != null) Text(source!),
          if (stages.isNotEmpty)
            Text(
              "${stages.length} jours · ${_km(stages.last['end'])}${input == null ? ' · Programme enregistré' : ' · Simulation'}",
            ),
          if (solo) ...[
            const Text(
              'Aperçu privé, sans réservation. Choisissez un tracé puis ajustez vos haltes.',
            ),
            if (widget.file != null)
              OutlinedButton(
                onPressed: busy ? null : () => load(url: widget.file),
                child: const Text('Utiliser le parcours'),
              ),
            if (widget.book != null && widget.atlas != null)
              OutlinedButton(
                onPressed: busy ? null : () => load(journal: true),
                child: const Text('Depuis mon carnet'),
              ),
            OutlinedButton(
              onPressed: busy ? null : () => load(),
              child: const Text('Choisir un GPX'),
            ),
          ],
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (solo ? points.isNotEmpty : routes.isNotEmpty && days.length <= 60)
            FilledButton(
              onPressed: busy ? null : split,
              child: const Text('Répartir sur plusieurs jours'),
            )
          else if (!solo)
            Text(
              routes.isEmpty
                  ? 'Ajoutez une trace au parcours de la sortie pour la répartir.'
                  : 'Découpage limité à 60 jours.',
            ),
          if (!solo && !widget.enabled)
            const Text(
              'Vous pouvez simuler un autre découpage sans changer le programme.',
            ),
        ],
      ),
      for (final (i, stage) in stages.indexed) card(i, stage),
      if (!solo && input != null && widget.enabled)
        FilledButton(
          onPressed: busy ? null : apply,
          child: const Text('Enregistrer le découpage'),
        ),
    ],
  );
}
