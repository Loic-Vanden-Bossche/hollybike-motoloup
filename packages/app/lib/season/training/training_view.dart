part of 'training.dart';

extension _TrainingView on _TrainingPageState {
  String _bikeLabel(TrainingRun run) =>
      run.bike == null ? 'Sans vélo associé' : bikeName(run.bike!);
  String _rideInfo(TrainingRun run) => [
    _bikeLabel(run),
    if (run.electric) 'Assistance électrique',
    if (run.load > 0) '${run.load.toStringAsFixed(1)} kg',
    run.indoor ? 'En intérieur' : 'En extérieur',
  ].join(' · ');
  Future<void> _distance(TrainingRun run) async {
    final field = GlobalKey<FormState>();
    int total = 0;
    final ok = await showRideSheet<bool>(
      context: context,
      builder: (ctx) => Form(
        key: field,
        child: RideSheetForm(
          title: 'Déclarer la distance',
          icon: Icons.straighten_rounded,
          footer: FilledButton(
            onPressed: () {
              if (field.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Déclarer'),
          ),
          children: [
            TextFormField(
              initialValue: run.meters == null
                  ? ''
                  : (run.meters! / 1000).toString(),
              decoration: const InputDecoration(
                labelText: 'Distance totale (km)',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final n = double.tryParse((value ?? '').replaceFirst(',', '.'));
                if (n == null || !n.isFinite || n <= 0 || n > 5000) {
                  return 'De 0,001 à 5 000 km.';
                }
                total = (n * 1000).round();
                final known = run.laps.fold<int>(
                  0,
                  (sum, l) => sum + (l['meters'] as int? ?? 0),
                );
                return total < known
                    ? 'Déjà parcouru · ${meterLabel(known)}'
                    : null;
              },
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      update(() => run.declareTotal(total));
      await _checkpoint(force: true);
    }
  }

  Widget preparation() {
    final theme = Theme.of(context);
    return ClubList(
      children: [
        ClubCard(
          title,
          icon: Icons.flag_outlined,
          highlighted: true,
          children: [
            Text(
              cycleLabels[activity] ?? 'Vélo',
              style: theme.textTheme.titleMedium,
            ),
            for (final block in rows(session, 'blocks'))
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 10,
                children: [
                  Text(block['name']),
                  Text(
                    '${block["repeat"] ?? 1} × ${block["unit"] == "seconds" ? clockLabel(block["target"]) : meterLabel(block["target"])}',
                    style: theme.textTheme.titleSmall,
                  ),
                ],
              ),
          ],
        ),
        ClubCard(
          'Avant de partir',
          icon: Icons.directions_bike_rounded,
          children: [
            SegmentedButton<bool>(
              direction: MediaQuery.textScalerOf(context).scale(14) > 18
                  ? Axis.vertical
                  : Axis.horizontal,
              segments: const [
                ButtonSegment(value: false, label: Text('En extérieur')),
                ButtonSegment(value: true, label: Text('En intérieur')),
              ],
              selected: {_indoor},
              showSelectedIcon: false,
              onSelectionChanged: _busy
                  ? null
                  : (v) => update(() => _indoor = v.first),
            ),
            RideChoiceField<String>(
              icon: Icons.pedal_bike_rounded,
              label: 'Vélo utilisé',
              value: _bike ?? '',
              options: {
                '': 'Sans vélo associé',
                for (final b in bikes) b: bikeName(b),
              },
              onChanged: (id) => update(() {
                _bike = id == '' ? null : id;
                _electric = _profile?.electric ?? false;
                _load = _profile?.load ?? 0;
              }),
            ),
            if (_bike != null)
              OutlinedButton.icon(
                onPressed: _busy ? null : () => openSensors(context, _bike!),
                icon: const Icon(Icons.sensors_rounded),
                label: const Text('Vérifier les capteurs'),
              ),
            ExpansionTile(
              key: ValueKey(_bike),
              tilePadding: EdgeInsets.zero,
              title: const Text('Assistance et chargement'),
              subtitle: Text(
                '${_electric ? "Avec assistance" : "Sans assistance"} · ${_load.toStringAsFixed(1)} kg',
              ),
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _electric,
                  onChanged: (v) => update(() => _electric = v),
                  title: const Text('Assistance électrique'),
                ),
                Slider(
                  value: _load.clamp(0, 150),
                  max: 150,
                  divisions: 300,
                  label: '$_load kg',
                  onChanged: (v) => update(() => _load = v),
                ),
              ],
            ),
            if (_indoor) ...[
              const Text(
                'Aucun accès GPS. Les mesures dépendent des capteurs associés. Vous pourrez déclarer la distance.',
              ),
            ] else ...[
              const Text(
                'Le GPS mesure votre parcours personnel. Ajoutez un GPX pour entendre les manœuvres en priorité.',
              ),
              if (_route != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_route!.title),
                  subtitle: Text(meterLabel(_route!.meters)),
                  trailing: IconButton(
                    tooltip: 'Retirer le GPX',
                    icon: const Icon(Icons.close),
                    onPressed: () => update(() => _route = null),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _perform(_chooseGpx),
                icon: const Icon(Icons.route_outlined),
                label: Text(
                  _route == null ? 'Ajouter un GPX' : 'Changer le GPX',
                ),
              ),
            ],
            const Text(
              'Une vibration signale les changements de bloc si votre téléphone le permet.',
            ),
            FilledButton.icon(
              onPressed: _busy ? null : () => _perform(_start),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(
                _indoor ? 'Démarrer en intérieur' : 'Démarrer la séance',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget resume(TrainingRun run) => ClubList(
    children: [
      ClubCard(
        title,
        icon: Icons.pause_circle_outline_rounded,
        highlighted: true,
        children: [
          Text(_rideInfo(run)),
          Text(
            '${run.completed} blocs sur ${run.legs.length} · ${clockLabel(run.seconds)}',
          ),
          Text('${run.title} · ${run.left} à parcourir'),
          const Text(
            'Copie sur ce téléphone. Le temps écoulé depuis la suspension est exclu.',
          ),
          if (!run.indoor)
            OutlinedButton(
              onPressed: _busy ? null : () => _perform(_chooseGpx),
              child: Text(_route?.title ?? 'Ajouter un GPX'),
            ),
          FilledButton(
            onPressed: _busy ? null : () => _perform(_start),
            child: const Text('Reprendre la séance'),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () {
                    update(run.stop);
                    unawaited(_checkpoint(force: true));
                  },
            child: const Text('Terminer ici'),
          ),
          TextButton(
            onPressed: _busy ? null : () => _perform(_discard),
            child: const Text('Effacer la copie locale'),
          ),
        ],
      ),
    ],
  );

  Widget active(TrainingRun run) {
    final values = _sensors?.display(now) ?? <String, dynamic>{};
    final count = _sensors?.links.length ?? 0;
    final connected =
        _sensors?.links.values.where((l) => l.state == 'ready').length ?? 0;
    return TrainingDashboard(
      run: run,
      title: title,
      metrics: values,
      sensors: count == 0 ? 'Sans capteur' : '$connected sur $count connectés',
      gps: run.indoor
          ? null
          : _gpsWarning ?? (_located ? 'GPS actif' : 'En attente du GPS'),
      onCommands: _moving || _busy ? null : _controls,
      onGuide: _route == null || _gps == null || _moving || run.indoor
          ? null
          : _navigate,
    );
  }

  Widget summary(TrainingRun run) => ClubList(
    children: [
      ClubCard(
        title,
        icon: Icons.flag_outlined,
        highlighted: true,
        children: [
          Text(_rideInfo(run)),
          Text(
            '${run.completed} blocs sur ${run.legs.length}',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (run.legs.isNotEmpty)
            LinearProgressIndicator(
              value: (run.completed / run.legs.length).clamp(0, 1),
              color: Theme.of(context).colorScheme.secondary,
              borderRadius: BorderRadius.circular(8),
            ),
          Text('Durée · ${clockLabel(run.seconds)}'),
          Text(
            'Distance · ${run.meters == null ? "Non mesuré" : meterLabel(run.meters!)}${run.declared ? " · Déclaré" : ""}',
          ),
          if (run.indoor && (run.meters == null || run.declared))
            OutlinedButton.icon(
              icon: const Icon(Icons.straighten_rounded),
              onPressed: _busy ? null : () => _distance(run),
              label: const Text('Déclarer la distance'),
            ),
          Text(
            run.indoor
                ? 'Séance privée sans point GPS. Vérifiez le vélo utilisé avant l’enregistrement.'
                : 'Votre relevé GPS et vos mesures resteront privés dans votre carnet.',
          ),
          FilledButton.icon(
            icon: const Icon(Icons.check_rounded),
            onPressed: _busy || _moving ? null : () => _perform(_save),
            label: const Text('Enregistrer le bilan'),
          ),
        ],
      ),
      ClubCard(
        'Mesures',
        icon: Icons.monitor_heart_outlined,
        children: [SensorChart(samples: run.samples)],
      ),
      ClubCard(
        'Blocs réalisés',
        children: [
          if (run.laps.isEmpty) const Text('Non mesuré'),
          for (final item in run.laps)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                item['state'] == 'done'
                    ? Icons.check_circle_outline
                    : Icons.timelapse_rounded,
              ),
              title: Text(
                '${session["blocks"][item["block"]]["name"]} · ${item["repeat"] + 1}',
              ),
              subtitle: Text(
                [
                  const {
                    'done': 'Terminé',
                    'partial': 'Interrompu',
                    'skip': 'Passé',
                  }[item['state']]!,
                  clockLabel(item['seconds']),
                  item['meters'] == null
                      ? 'Non mesuré'
                      : meterLabel(item['meters']),
                ].join(' · '),
              ),
            ),
        ],
      ),
      TextButton(
        onPressed: _busy || _moving ? null : () => _perform(_discard),
        child: const Text('Effacer la copie locale'),
      ),
    ],
  );
}

class TrainingDashboard extends StatelessWidget {
  final TrainingRun run;
  final String title, sensors;
  final String? gps;
  final JsonMap metrics;
  final VoidCallback? onCommands, onGuide;
  const TrainingDashboard({
    super.key,
    required this.run,
    required this.title,
    required this.sensors,
    required this.metrics,
    this.gps,
    this.onCommands,
    this.onGuide,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final next = run.legs.elementAtOrNull(run.index + 1);
    final show = metrics.isEmpty ? ['cadence', 'power'] : metrics.keys;
    return ClubList(
      children: [
        ClubCard(
          run.counter,
          icon: run.indoor
              ? Icons.timer_outlined
              : Icons.directions_bike_rounded,
          highlighted: true,
          children: [
            Text(
              run.paused ? 'Séance en pause' : run.title,
              style: theme.textTheme.titleLarge,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  run.left,
                  style: theme.textTheme.displayLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.secondary,
                    letterSpacing: -1,
                  ),
                ),
              ),
            ),
            Text(
              run.leg?.timed == true ? 'Temps restant' : 'Distance restante',
              style: theme.textTheme.bodyMedium,
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: LinearProgressIndicator(
                value: 1 - run.remaining / (run.leg?.target ?? 1),
                minHeight: 8,
                color: scheme.secondary,
              ),
            ),
            if (next != null)
              Text('Ensuite · ${next.title} · ${next.label(next.target)}'),
            if (onGuide != null)
              FilledButton.icon(
                onPressed: onGuide,
                icon: const Icon(Icons.navigation_outlined),
                label: const Text('Retour au guidage'),
              ),
            OutlinedButton.icon(
              onPressed: onCommands,
              icon: const Icon(Icons.tune_rounded),
              label: Text(
                onCommands == null ? 'Commandes à l’arrêt' : 'Gérer le bloc',
              ),
            ),
          ],
        ),
        ClubCard(
          title,
          icon: Icons.timeline_rounded,
          children: [
            Text(
              'Durée · ${clockLabel(run.seconds)}${run.meters == null ? "" : " · ${meterLabel(run.meters!)}"}${run.declared ? " · Déclaré" : ""}',
            ),
            Text([?gps, sensors].join(' · ')),
            const Divider(),
            for (final key in show)
              Wrap(
                spacing: 10,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(sensorMetrics[key]!.$1),
                  Text(
                    metrics[key] == null
                        ? 'Non mesuré'
                        : sensorValue(key, metrics[key]),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
