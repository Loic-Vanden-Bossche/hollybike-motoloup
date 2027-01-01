part of 'season.dart';

String _source(JsonMap r) => switch (r['source']) {
  'fit' => r['device'] ?? 'Compteur FIT',
  'training' => 'Séance guidée',
  _ => 'Téléphone',
};
String _recordName(JsonMap r) => "${r['name']} · ${_date(r['start'])}";
String _summary(JsonMap r) =>
    "${_activity(r['activity'])} · ${_source(r)}\n${_time(r['seconds'])} · ${_km(r['meters'])}${r['declared'] == true ? ' · Déclaré' : ''}${r['indoor'] == true ? ' · En intérieur' : ''}";
String _load(JsonMap r) =>
    "${r['electric'] == true ? 'Assistance électrique' : 'Vélo classique'} · ${_value(r['load'], 'kg')} de charge";

List<List<List<double>>> _lines(List<JsonMap> samples) {
  final lines = <List<List<double>>>[];
  var run = <List<double>>[];
  for (final point in samples) {
    if (point['lon'] != null && point['lat'] != null) {
      run.add([
        (point['lon'] as num).toDouble(),
        (point['lat'] as num).toDouble(),
      ]);
    } else {
      if (run.length > 1) lines.add(run);
      run = [];
    }
  }
  if (run.length > 1) lines.add(run);
  return lines;
}

Widget _track(
  List<List<List<double>>> trace, [
  List<List<List<double>>> other = const [],
]) => ClipRRect(
  borderRadius: BorderRadius.circular(18),
  child: SizedBox(
    height: 175,
    child: RoutePreview(
      lines: trace,
      plan: other,
      dashed: true,
      cacheOnly: true,
    ),
  ),
);

enum _FitUse { current, replace, separate }

extension _Journal on _SeasonState {
  Future<void> importFit() => run(() async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null || !mounted) return;
    if (file.extension?.toLowerCase() != 'fit') {
      throw const FormatException(
        'Sélectionnez un fichier FIT de 4 Mo maximum.',
      );
    }
    final buffer = BytesBuilder(copy: false);
    await for (final part in file.readAsByteStream()) {
      if (buffer.length + part.length > 4194304) {
        throw const FormatException('Fichier trop volumineux.');
      }
      buffer.add(part);
    }
    final bytes = buffer.takeBytes();
    if (bytes.length < 15) {
      throw const FormatException('Fichier FIT incomplet.');
    }
    final revision = data['revision'];
    final response = await widget.preview(bytes);
    if (!mounted) return;
    if (response['duplicate'] == true) {
      notice('Ce fichier a déjà été importé. Le carnet est inchangé.');
      return;
    }
    final record = response['record'] as JsonMap;
    final matches = _list(response['matches']);
    final uploaded = _lines(_list(response['samples']));
    JsonMap? match = matches.firstOrNull;
    var use = matches.isEmpty ? _FitUse.separate : _FitUse.current;
    var request = match == null
        ? null
        : widget.fetch(
            "/season/record?key=${Uri.encodeQueryComponent(match['key'])}",
          );
    final confirmed = await _edit(
      context,
      'Comparer les enregistrements',
      'Valider mon choix',
      (refresh) => [
        Text(_recordName(record)),
        Text(_summary(record)),
        SensorChart(samples: _list(response['samples'])),
        if (match != null) ...[
          if (matches.length > 1)
            _options<String>(
              'Source à comparer',
              match!['key'],
              {for (final r in matches) r['key']: _recordName(r)},
              (key) => refresh(() {
                match = matches.firstWhere((r) => r['key'] == key);
                use = _FitUse.current;
                request = widget.fetch(
                  '/season/record?key=${Uri.encodeQueryComponent(key)}',
                );
              }),
            ),
          const Divider(),
          Text(_recordName(match!)),
          Text(_summary(match!)),
          FutureBuilder<JsonMap>(
            future: request,
            builder: (_, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snapshot.data == null) {
                return const Text('Aperçu de la source indisponible.');
              }
              final samples = _list(snapshot.data!['samples']);
              final lines = _lines(samples);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  if (uploaded.isNotEmpty) _track(uploaded, lines),
                  if (uploaded.isNotEmpty && lines.isNotEmpty)
                    const Text(
                      'Trait plein · fichier FIT. Pointillés · source actuelle.',
                    ),
                  SensorChart(samples: samples),
                ],
              );
            },
          ),
          _options<_FitUse>('Source à compter', use, const {
            _FitUse.current: 'Garder la source actuelle',
            _FitUse.replace: 'Retenir le fichier FIT',
            _FitUse.separate: 'Deux activités distinctes',
          }, (v) => refresh(() => use = v)),
          Text(switch (use) {
            _FitUse.current =>
              'Le fichier ne sera pas importé. Le carnet reste inchangé.',
            _FitUse.replace => 'L’activité actuelle restera consultable. Seul le fichier FIT comptera dans vos totaux.',
            _FitUse.separate => 'Les deux activités compteront dans vos totaux. Choisissez cette option uniquement pour deux efforts différents.',
          }),
        ] else ...[
          if (uploaded.isNotEmpty) _track(uploaded),
          const Text(
            'Aucune activité proche détectée. Cette activité restera privée.',
          ),
        ],
      ],
      icon: Icons.compare_arrows_rounded,
    );
    if (!mounted || !confirmed || use == _FitUse.current) return;
    if (match != null && use == _FitUse.separate) {
      if (!await _confirm(
            context,
            'Compter deux activités ?',
            'Vérifiez que le fichier et l’activité du carnet correspondent à deux efforts différents. Sinon, le même trajet sera compté deux fois.',
            'Compter les deux',
          ) ||
          !mounted) {
        return;
      }
    }
    final key = use == _FitUse.replace
        ? '&replace=${Uri.encodeQueryComponent(match!['key'])}'
        : '';
    if (await widget.submit({
      'action': 'importFile',
      'bytes': bytes,
      'path': '/season/import?revision=$revision$key',
    })) {
      notice('Activité ajoutée au carnet sportif.');
    }
  });

  Future<void> detail(JsonMap record) => run(() async {
    final key = Uri.encodeQueryComponent(record['key']);
    final response = await widget.fetch('/season/record?key=$key');
    if (!mounted) return;
    final samples = _list(response['samples']), lines = _lines(samples);
    final save = await _edit(
      context,
      'Fiche de l’activité',
      'Exporter l’activité FIT',
      (_) => [
        Text(_summary(record)),
        if (record['activity'] != 'moto') Text(_load(record)),
        if (lines.isNotEmpty && record['indoor'] != true) _track(lines),
        SensorChart(samples: samples),
        const Text(
          'Le fichier contient les positions et mesures disponibles. Choisissez à qui vous le transmettez.',
        ),
      ],
      icon: Icons.query_stats_rounded,
      subtitle: _recordName(record),
    );
    if (!save || !mounted) return;
    final bytes = await widget.bytes('/season/export?key=$key');
    if (mounted) {
      await FilePicker.saveFile(
        fileName: "HollyBike-${record['start']}.fit",
        bytes: bytes,
      );
    }
  });

  Widget journal() {
    final selected = records.where((r) => r['selected'] == true).toList();
    final indoor = selected.where((r) => r['indoor'] == true);
    final distance = selected
        .where((r) => r['indoor'] != true)
        .map((r) => r['meters'])
        .whereType<int>();
    return ClubList(
      children: [
        ClubCard(
          'Carnet sportif',
          icon: Icons.watch_outlined,
          highlighted: true,
          children: [
            if (records.isEmpty)
              const Text(
                'Les séances enregistrées et les balades synchronisées apparaîtront ici.',
              )
            else
              _SeasonStats([
                (
                  selected.length > 1
                      ? 'Activités retenues'
                      : 'Activité retenue',
                  '${selected.length}',
                ),
                if (distance.isNotEmpty)
                  ('En extérieur', _km(distance.reduce((a, b) => a + b))),
              ]),
            if (indoor.isNotEmpty)
              _SeasonFact(
                Icons.home_outlined,
                "En intérieur · ${_time(indoor.fold<int>(0, (n, r) => n + (r['seconds'] as int? ?? 0)))} · hors carte",
              ),
            FilledButton.icon(
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('Importer une activité'),
              onPressed: importFit,
            ),
            const _SeasonFact(
              Icons.lock_outline_rounded,
              'Fichier FIT de votre compteur ou de votre montre. Les relevés restent privés.',
            ),
          ],
        ),
        for (final r in records)
          ClubCard(
            r['name'],
            icon: r['activity'] == 'moto'
                ? Icons.two_wheeler_rounded
                : Icons.directions_bike_rounded,
            children: [
              _SeasonFact(Icons.event_outlined, _date(r['start'])),
              Text(_summary(r)),
              if (r['selected'] == false)
                const _SeasonFact(
                  Icons.visibility_off_outlined,
                  'Source écartée · hors totaux',
                ),
              OutlinedButton.icon(
                icon: const Icon(Icons.query_stats_rounded),
                onPressed: () => detail(r),
                label: const Text('Mesures et export FIT'),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> compare(List<JsonMap> items) async {
    final values = {for (final r in items) r['key'] as String: _recordName(r)};
    final form = <String, dynamic>{
      'first': items.first['key'],
      'second': items[1]['key'],
      'from': 0,
    };
    final ok = await _edit(
      context,
      'Comparer deux passages',
      'Comparer',
      (refresh) => [
        for (final key in ['first', 'second'])
          _options<String>(
            key == 'first' ? 'Passage de référence' : 'Autre passage',
            form[key],
            values,
            (v) => refresh(() => form[key] = v),
          ),
        const Text(
          'Délimitez la montée par ses kilomètres sur le premier passage. Laissez la fin vide pour aller jusqu’à l’arrivée.',
        ),
        _number(form, 'from', 'Pied de la montée (km)', decimal: true),
        _number(form, 'to', 'Sommet (km)', decimal: true, optional: true),
      ],
      icon: Icons.terrain_outlined,
      validate: () => form['first'] == form['second']
          ? 'Choisissez deux trajets différents.'
          : form['to'] != null && form['to'] - form['from'] < .1
          ? 'Sélectionnez au moins 100 mètres.'
          : null,
    );
    if (!ok || !mounted) return;
    await run(() async {
      final query = Uri(
        queryParameters: {
          for (final key in ['first', 'second']) key: form[key] as String,
          for (final key in ['from', 'to'])
            if (form[key] != null) key: (form[key] * 1000).round().toString(),
        },
      ).query;
      final response = await widget.fetch('/season/compare?$query');
      if (mounted) update(() => comparison = response);
    });
  }

  Widget ascents() {
    final items = records
        .where(
          (r) =>
              r['selected'] == true &&
              r['activity'] != 'moto' &&
              r['indoor'] != true,
        )
        .toList();
    final pair = comparison;
    final sections = _list(pair?['sections']);
    return ClubList(
      children: [
        ClubCard(
          'Mes ascensions',
          icon: Icons.terrain_outlined,
          highlighted: true,
          children: [
            const Text(
              'Choisissez deux passages sur une montée. Les portions sans correspondance ne comptent pas dans les écarts.',
            ),
            if (items.length < 2) ...[
              _SeasonFact(
                Icons.directions_bike_rounded,
                items.isEmpty
                    ? 'Enregistrez ou importez deux activités vélo en extérieur.'
                    : 'Encore une activité vélo en extérieur pour comparer vos passages.',
              ),
              FilledButton.icon(
                icon: const Icon(Icons.file_upload_outlined),
                onPressed: importFit,
                label: const Text('Importer une activité'),
              ),
            ] else
              FilledButton.icon(
                icon: const Icon(Icons.compare_arrows_rounded),
                onPressed: () => compare(items),
                label: const Text('Comparer deux passages'),
              ),
          ],
        ),
        if (pair != null) ...[
          ClubCard(
            "${_km(pair['common'])} en commun sur ${_km(pair['length'])}",
            children: [
              for (final key in ['first', 'second'])
                Text(
                  "${key == 'first' ? 'A' : 'B'} · ${_recordName(pair[key])}\n${_load(pair[key])}",
                  style: TextStyle(
                    color: key == 'first'
                        ? Theme.of(context).colorScheme.secondary
                        : Theme.of(context).colorScheme.tertiary,
                  ),
                ),
              if (pair['common'] == 0)
                const Text('Pas de portion commune documentée.'),
              if (sections.isNotEmpty) ...[
                SizedBox(
                  height: 142,
                  child: CustomPaint(
                    painter: _Climb(
                      sections,
                      pair['length'],
                      Theme.of(context).colorScheme,
                    ),
                  ),
                ),
                const Text('Vitesse moyenne en km/h · distance depuis le pied'),
              ],
            ],
          ),
          for (final section in sections)
            ClubCard(
              "${_km(section['from'])} – ${_km(section['to'])}",
              children: [
                for (final (key, label, unit) in const [
                  ('seconds', 'Temps', 's'),
                  ('speed', 'Vitesse', 'km/h'),
                  ('ascent', 'Montée', 'm'),
                  ('pause', 'Pauses', 's'),
                  ('power', 'Puissance', 'W'),
                ])
                  MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 4,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          children: [
                            Text(
                              label,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              "Écart · ${_delta(section['first']?[key], section['second']?[key], unit)}",
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 16,
                          children: [
                            for (final side in ['first', 'second'])
                              Text(
                                "${side == 'first' ? 'A' : 'B'} · ${_value(section[side]?[key], unit)}",
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: side == 'first'
                                          ? Theme.of(context)
                                                .colorScheme
                                                .secondary
                                          : Theme.of(context)
                                                .colorScheme
                                                .tertiary,
                                    ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ],
    );
  }
}

class _Climb extends CustomPainter {
  final List<JsonMap> rows;
  final int length;
  final ColorScheme colors;
  _Climb(this.rows, this.length, this.colors);
  @override
  void paint(Canvas canvas, Size size) {
    final maxSpeed = [
      1.0,
      for (final row in rows)
        for (final side in ['first', 'second'])
          if (row[side]?['speed'] != null)
            (row[side]['speed'] as num).toDouble(),
    ].reduce(math.max);
    final grid = Paint()..color = colors.outlineVariant;
    for (int i = 1; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (final side in ['first', 'second']) {
      final pen = Paint()
        ..strokeWidth = 2.5
        ..color = side == 'first' ? colors.secondary : colors.tertiary;
      Offset? last;
      for (final row in rows) {
        final num? value = row[side]?['speed'];
        if (value == null) {
          last = null;
          continue;
        }
        final x = (row['from'] + row['to']) / 2 * size.width / length;
        final p = Offset(x, size.height * (1 - value / maxSpeed));
        canvas.drawCircle(p, 2.5, pen);
        if (last != null) canvas.drawLine(last, p, pen);
        last = p;
      }
    }
  }

  @override
  bool shouldRepaint(_Climb old) => old.rows != rows || old.colors != colors;
}
