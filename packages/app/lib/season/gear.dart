part of 'season.dart';

const _parts = {
  'chain': 'Chaîne',
  'tire': 'Pneu',
  'wheel': 'Roues',
  'pad': 'Plaquettes',
  'battery': 'Batterie',
  'other': 'Autre',
};
int _cents(num value) => (value * 100).round();

extension _Gear on _SeasonState {
  Future<String?> _saveGear(int revision, JsonMap change) async {
    if (!mounted) return null;
    if (revision != data['revision']) {
      return 'Le carnet a changé. Vérifiez la monture avant de reprendre cette modification.';
    }
    return await submit({...change, 'revision': revision})
        ? null
        : 'Enregistrement non confirmé. Votre saisie reste ici. Vérifiez les informations et la connexion avant de réessayer.';
  }

  Future<void> cycle([JsonMap? profile]) async {
    final revision = data['revision'] as int;
    final b = <String, dynamic>{
      'name': '',
      'activity': 'road',
      'electric': false,
      ...?profile,
    };
    final ok = await _edit(
      context,
      'Mon vélo',
      'Enregistrer la monture',
      (refresh) => [
        if (profile == null) ...[
          _text(b, 'name', 'Nom du vélo', max: 60),
          _options<String>(
            'Pratique',
            b['activity'],
            cycleLabels,
            (v) => refresh(() => b['activity'] = v),
          ),
        ] else
          Text("${b['name']} · ${_activity(b['activity'])}"),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Assistance électrique'),
          value: b['electric'],
          onChanged: (v) => refresh(() => b['electric'] = v),
        ),
        if (b['electric'] == true) ...[
          _number(
            b,
            'capacity',
            'Capacité de la batterie (Wh)',
            min: 1,
            max: 5000,
            decimal: true,
            optional: true,
          ),
          _number(
            b,
            'estimate',
            'Consommation prévue (Wh/km)',
            min: .01,
            max: 500,
            decimal: true,
            optional: true,
          ),
        ],
        const Text(
          'La fiche de saison relie vos entraînements, les pièces et les relevés. Les réglages de guidage restent sur le téléphone.',
        ),
      ],
      icon: Icons.pedal_bike_rounded,
      validate: () =>
          profile == null &&
              cycles.containsKey("c:${b['activity']}:${b['name']}")
          ? 'Cette monture existe déjà.'
          : null,
      save: () {
        final payload = JsonMap.of(b)
          ..['key'] = "c:${b['activity']}:${b['name']}";
        if (b['electric'] != true) {
          payload.remove('capacity');
          payload.remove('estimate');
        }
        return _saveGear(revision, {'action': 'bike', 'bike': payload});
      },
    );
    if (ok && mounted) {
      update(() => bike = "c:${b['activity']}:${b['name']}");
    }
  }

  Widget equipment() => ClubList(
    children: [
      ClubCard(
        'Mes montures',
        icon: Icons.pedal_bike,
        highlighted: true,
        children: [
          const Text(
            'Associez les capteurs au bon vélo. Les relevés d’entretien suivent la monture utilisée au départ.',
          ),
          FilledButton.icon(
            onPressed: () => cycle(),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un vélo'),
          ),
        ],
      ),
      for (final b in [
        ...cycles.values,
        ...bikes.where((b) => b['activity'] == 'moto'),
      ])
        ClubCard(
          b['name'],
          icon: b['activity'] == 'moto'
              ? Icons.two_wheeler_rounded
              : b['electric'] == true
              ? Icons.electric_bike_rounded
              : Icons.directions_bike_rounded,
          children: [
            Text(
              "${_activity(b['activity'])}${b['electric'] == true ? ' · Assistance électrique' : ''}",
            ),
            if (b['activity'] != 'moto') ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.bluetooth),
                label: const Text('Capteurs'),
                onPressed: () => openSensors(context, b['key']),
              ),
              TextButton(
                onPressed: () => cycle(b),
                child: Text(
                  bikeNames.containsKey(b['key'])
                      ? 'Profil de saison'
                      : 'Utiliser pour la saison',
                ),
              ),
            ],
            if (bikeNames.containsKey(b['key']))
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.build_outlined),
                    onPressed: () => update(() {
                      bike = b['key'];
                      archived = false;
                      tab = 'Composants';
                    }),
                    label: const Text('Composants'),
                  ),
                  if (b['electric'] == true || b['activity'] == 'moto')
                    TextButton.icon(
                      icon: const Icon(Icons.speed_rounded),
                      onPressed: () => update(() {
                        bike = b['key'];
                        tab = 'Consommation';
                      }),
                      label: const Text('Consommation'),
                    ),
                ],
              ),
          ],
        ),
    ],
  );

  Future<void> component(String action, String initial, [JsonMap? item]) async {
    final revision = data['revision'] as int;
    final choices = Map.of(bikeNames);
    if (action == 'move') choices.remove(initial);
    final model = <String, dynamic>{
      'at': DateTime.now().millisecondsSinceEpoch,
      if (item != null) 'id': item['id'],
      if (action == 'part') ...{'kind': 'wheel', 'bike': initial},
      if (action == 'move') ...{'from': initial, 'bike': choices.keys.first},
    };
    final label = const {
      'part': 'Ajouter une pièce',
      'move': 'Transférer cette pièce',
      'service': 'Ajouter une intervention',
      'retire': 'Retirer la pièce',
    }[action]!;
    final ok = await _edit(
      context,
      label,
      action == 'move' ? 'Confirmer le transfert' : 'Enregistrer',
      (refresh) => [
        if (action == 'part') ...[
          _text(model, 'name', 'Nom de la pièce'),
          _options<String>(
            'Type',
            model['kind'],
            _parts,
            (v) => refresh(() => model['kind'] = v),
          ),
          _number(
            model,
            'km',
            'Échéance en km (facultatif)',
            min: 1,
            max: 2000000,
            optional: true,
          ),
          _number(
            model,
            'limitHours',
            'Échéance en heures (facultatif)',
            min: 1,
            max: 1000000,
            optional: true,
          ),
        ],
        if (action == 'part' || action == 'move')
          _options<String>(
            action == 'move' ? 'Destination' : 'Monture',
            model['bike'],
            choices,
            (v) => refresh(() => model['bike'] = v),
          ),
        _when(model, 'at', refresh),
        if (action == 'move')
          _SeasonFact(
            Icons.info_outline_rounded,
            "La pièce passe de ${bikeNames[initial]} à ${bikeNames[model['bike']]}. Son historique, ses factures et ses seuils la suivent. L’usage est recalculé selon la monture au départ de chaque activité.",
          ),
        if (action == 'retire')
          const _SeasonFact(
            Icons.info_outline_rounded,
            'Le cumul s’arrête à cette date. La pièce reste consultable dans les archives. Ajoutez sa remplaçante comme nouvelle pièce.',
          ),
        if (action == 'service') ...[
          _text(model, 'text', 'Intervention', max: 600),
          _number(
            model,
            'euros',
            'Montant (€)',
            decimal: true,
            max: 1000000,
            optional: true,
          ),
          _text(
            model,
            'invoice',
            'Référence de facture privée',
            max: 120,
            optional: true,
          ),
        ],
      ],
      icon: switch (action) {
        'move' => Icons.swap_horiz_rounded,
        'retire' => Icons.archive_outlined,
        'service' => Icons.handyman_outlined,
        _ => Icons.build_outlined,
      },
      subtitle: item == null ? null : "${item['name']} · ${bikeNames[initial]}",
      validate: () {
        if (item == null) return null;
        if (action == 'service') {
          final first =
              _list(item['moves']).firstOrNull?['at'] ?? item['since'];
          return model['at'] < first
              ? 'La première pose date du ${_date(first)}. Choisissez une date à partir de cette pose.'
              : null;
        }
        if (model['at'] <= item['since']) {
          return 'Choisissez une date après la dernière pose du ${_date(item['since'])}.';
        }
        if (action == 'retire' &&
            _list(item['services']).any((s) => s['at'] > model['at'])) {
          return 'Le retrait ne peut pas précéder la dernière intervention.';
        }
        return null;
      },
      save: () {
        // Convert units on a copy so a failed submission can be edited and retried.
        final payload = JsonMap.of(model);
        final km = payload.remove('km');
        final euros = payload.remove('euros');
        return _saveGear(revision, {
          'action': action,
          ...payload,
          if (km != null) 'limitMeters': km * 1000,
          if (euros != null) 'cost': _cents(euros),
        });
      },
    );
    if (ok && mounted) {
      update(() {
        bike = model['bike'] ?? initial;
        archived = action == 'retire';
      });
    }
  }

  Widget parts() {
    final names = bikeNames;
    if (names.isEmpty) {
      return emptyGear('Ajoutez une monture pour suivre vos pièces.');
    }
    final current = names.containsKey(bike) ? bike! : names.keys.first;
    final items = _list(data['components'])
        .where((p) => p['bike'] == current && p['retired'] == archived);
    return ClubList(
      children: [
        ClubCard(
          'Carnet d’entretien',
          icon: Icons.build_outlined,
          highlighted: true,
          children: [
            _options<String>(
              'Monture',
              current,
              names,
              (v) => update(() => bike = v),
              icon: Icons.garage_outlined,
            ),
            FilledButton.icon(
              icon: const Icon(Icons.add_rounded),
              onPressed: () => component('part', current),
              label: const Text('Ajouter une pièce'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: archived,
              title: const Text('Voir les pièces retirées'),
              onChanged: (v) => update(() => archived = v),
            ),
            if (items.isEmpty)
              Text(
                archived
                    ? 'Aucune pièce retirée.'
                    : 'Aucune pièce montée sur cette monture.',
              ),
          ],
        ),
        for (final p in items)
          ClubCard(
            p['name'],
            key: ValueKey(p['id']),
            icon: archived
                ? Icons.inventory_2_outlined
                : switch (p['kind']) {
                    'battery' => Icons.battery_charging_full_rounded,
                    'chain' => Icons.link_rounded,
                    'wheel' || 'tire' => Icons.tire_repair_rounded,
                    _ => Icons.build_circle_outlined,
                  },
            children: [
              Text(
                "${_parts[p['kind']]} · ${names[current]} · ${archived ? 'Pose le' : 'Depuis le'} ${_date(p['since'], day: true)}",
              ),
              if (p['until'] != null)
                _SeasonFact(
                  Icons.archive_outlined,
                  "Retirée le ${_date(p['until'])}",
                ),
              _SeasonStats([
                ('Distance', _km(p['meters'])),
                ('Durée', _time(p['seconds'])),
              ]),
              if (p['limitMeters'] != null)
                _gauge(
                  'Kilométrage',
                  p['meters'],
                  p['limitMeters'],
                  _km(p['limitMeters']),
                  (meters) => meters < 1000 ? '$meters m' : _km(meters),
                ),
              if (p['limitHours'] != null)
                _gauge(
                  'Durée',
                  p['seconds'],
                  p['limitHours'] * 3600,
                  "${p['limitHours']} h",
                  _time,
                ),
              ExpansionTile(
                leading: Icon(
                  Icons.history_rounded,
                  color: Theme.of(context).colorScheme.secondary,
                ),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 6),
                title: const Text('Historique et factures'),
                children: _history(p, names),
              ),
              if (!archived) ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.handyman_outlined),
                  onPressed: () => component('service', current, p),
                  label: const Text('Ajouter une intervention'),
                ),
                if (names.length > 1)
                  TextButton.icon(
                    icon: const Icon(Icons.swap_horiz_rounded),
                    onPressed: () => component('move', current, p),
                    label: const Text('Transférer cette pièce'),
                  ),
                TextButton.icon(
                  icon: const Icon(Icons.archive_outlined),
                  onPressed: () => component('retire', current, p),
                  label: const Text('Retirer la pièce'),
                ),
              ],
            ],
          ),
      ],
    );
  }

  List<Widget> _history(JsonMap part, Map<String, String> names) {
    final events = [..._list(part['moves']), ..._list(part['services'])]
      ..sort((a, b) => (b['at'] as int).compareTo(a['at']));
    return [
      for (final entry in events)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 5,
            children: [
              Text(
                entry['text'] ??
                    "Pose · ${names[entry['bike']] ?? 'Monture précédente'}",
                style: Theme.of(context).textTheme.titleSmall,
              ),
              _SeasonFact(
                Icons.calendar_today_outlined,
                [
                  _date(entry['at']),
                  if (entry['cost'] != null) formatEventMoney(entry['cost']),
                ].join(' · '),
              ),
              if ((entry['invoice'] as String?)?.isNotEmpty == true)
                _SeasonFact(
                  Icons.receipt_long_outlined,
                  "Facture · ${entry['invoice']}",
                ),
            ],
          ),
        ),
    ];
  }

  Widget _gauge(
    String label,
    int used,
    int limit,
    String end,
    String Function(int) format,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      if (archived)
        Text('$label · $end')
      else if (used >= limit)
        _SeasonFact(
          Icons.warning_amber_rounded,
          '$label · $end · Échéance atteinte',
        )
      else
        Text('Échéance · $end · Reste ${format(limit - used)}'),
      LinearProgressIndicator(
        semanticsLabel: '$label · $end',
        value: limit > 0 ? (used / limit).clamp(0, 1) : 1,
        color: used >= limit
            ? Theme.of(context).colorScheme.tertiary
            : Theme.of(context).colorScheme.secondary,
        minHeight: 6,
        borderRadius: BorderRadius.circular(8),
      ),
    ],
  );
  Widget emptyGear(String message) => ClubList(
    children: [
      ClubCard(
        'Mes montures',
        icon: Icons.pedal_bike_rounded,
        highlighted: true,
        children: [
          Text(message),
          FilledButton.icon(
            icon: const Icon(Icons.arrow_forward_rounded),
            onPressed: () => update(() => tab = 'Matériel'),
            label: const Text('Ouvrir le matériel'),
          ),
        ],
      ),
    ],
  );

  Future<void> addReading(JsonMap mount, JsonMap? previous) async {
    final revision = data['revision'] as int;
    final moto = mount['activity'] == 'moto';
    final model = <String, dynamic>{
      'id': 0,
      'bike': mount['key'],
      'at': DateTime.now().millisecondsSinceEpoch,
      'full': moto,
    };
    await _edit(
      context,
      'Ajouter un relevé',
      'Enregistrer le relevé',
      (refresh) => [
        if (previous != null)
          _SeasonFact(
            Icons.history_rounded,
            "Dernier relevé · ${_date(previous['at'])} · ${_value(previous['odometer'], 'km')}",
          ),
        _when(model, 'at', refresh),
        _number(
          model,
          'odometer',
          'Compteur total (km)',
          decimal: true,
          max: 10000000,
        ),
        _number(
          model,
          'amount',
          moto ? 'Volume (litres)' : 'Énergie mesurée (Wh, facultatif)',
          optional: !moto,
          decimal: true,
          min: moto ? 0.001 : 0.01,
          max: moto ? 500 : 5000,
        ),
        _number(model, 'euros', 'Dépense (€)', decimal: true, max: 1000000),
        if (moto)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Plein complet'),
            value: model['full'],
            onChanged: (v) => refresh(() => model['full'] = v),
          )
        else ...[
          _number(model, 'before', 'Charge avant (%)', max: 99),
          _number(model, 'after', 'Charge après (%)', min: 1, max: 100),
        ],
        _number(
          model,
          'forecast',
          'Autonomie prévue (km, facultatif)',
          decimal: true,
          optional: true,
          max: 50000,
        ),
      ],
      icon: moto
          ? Icons.local_gas_station_outlined
          : Icons.electric_bike_rounded,
      subtitle: mount['name'],
      validate: () {
        if (previous != null) {
          if (model['at'] <= previous['at']) {
            return "Choisissez une date après le relevé du ${_date(previous['at'])}.";
          }
          if (model['odometer'] < previous['odometer']) {
            return "Le compteur doit atteindre au moins ${_value(previous['odometer'], 'km')}.";
          }
        }
        return !moto && model['before'] >= model['after']
            ? 'Le niveau après recharge doit augmenter.'
            : null;
      },
      save: () {
        final reading = JsonMap.of(model);
        reading['cost'] = _cents(reading.remove('euros'));
        return _saveGear(revision, {'action': 'reading', 'reading': reading});
      },
    );
  }

  Widget energy() {
    final options = {
      for (final b in bikes)
        if (b['electric'] == true || b['activity'] == 'moto')
          b['key'] as String: b['name'] as String,
    };
    if (options.isEmpty) {
      return emptyGear(
        'Ajoutez une moto au garage ou un vélo électrique dans Matériel.',
      );
    }
    final current = options.containsKey(bike) ? bike! : options.keys.first;
    final mount = bikes.firstWhere((b) => b['key'] == current);
    final moto = mount['activity'] == 'moto';
    final stats = _list(data['consumptions'])
        .where((r) => r['bike'] == current)
        .firstOrNull;
    final entries =
        _list(data['readings']).where((r) => r['bike'] == current).toList()
          ..sort((a, b) => (b['at'] as int).compareTo(a['at']));
    final unit = moto ? 'L/100 km' : 'Wh/km';
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    return ClubList(
      children: [
        ClubCard(
          'Consommation',
          icon: moto ? Icons.local_gas_station_outlined : Icons.electric_bike,
          highlighted: true,
          children: [
            _options<String>(
              'Monture',
              current,
              options,
              (v) => update(() => bike = v),
              icon: moto
                  ? Icons.two_wheeler_rounded
                  : Icons.electric_bike_rounded,
            ),
            _SeasonStats([
              ('Dépenses totales', formatEventMoney(stats?['spent'] ?? 0)),
              if (stats?['rate'] != null)
                (
                  largeText ? 'Dernière moyenne ($unit)' : 'Dernière moyenne',
                  _value(stats!['rate'], largeText ? '' : unit, 2),
                ),
            ]),
            if (stats?['rate'] != null) ...[
              _SeasonFact(
                Icons.receipt_long_outlined,
                "${stats!['count']} relevés sur ${_value(stats['distance'], 'km')}",
              ),
              if (stats['range'] != null)
                _SeasonFact(
                  Icons.route_outlined,
                  "Autonomie estimée · ${_value(stats['range'], 'km')}",
                )
              else if (!moto)
                const _SeasonFact(
                  Icons.battery_charging_full_rounded,
                  'Renseignez la capacité de la batterie dans Matériel pour estimer l’autonomie.',
                ),
              if (stats['delta'] != null)
                _SeasonFact(
                  Icons.compare_arrows_rounded,
                  "Écart avec la prévision · ${_delta(0, stats['delta'], 'km')}",
                ),
              OutlinedButton.icon(
                icon: const Icon(Icons.tune_rounded),
                onPressed: () async {
                  if (await _confirm(
                        context,
                        'Ajuster le profil ?',
                        "${mount['name']} · ${mount['estimate'] == null ? '' : '${_value(mount['estimate'], unit, 2)} → '}${_value(stats['rate'], unit, 2)}. L’historique reste inchangé.",
                        'Confirmer',
                      ) &&
                      mounted) {
                    await submit({'action': 'adjust', 'bike': mount});
                  }
                },
                label: const Text('Ajuster le profil'),
              ),
            ] else
              Text(
                moto
                    ? 'Le calcul attend deux pleins complets. Les pleins partiels entre les deux seront inclus.'
                    : 'Le calcul demande des recharges avec les quantités d’énergie connues et une distance parcourue.',
              ),
            FilledButton.icon(
              icon: const Icon(Icons.add_rounded),
              onPressed: () => addReading(mount, entries.firstOrNull),
              label: const Text('Ajouter un relevé'),
            ),
          ],
        ),
        if (_list(stats?['trips']).isNotEmpty)
          ClubCard(
            'Coût estimé par trajet',
            children: [
              for (final cost in _list(stats?['trips']))
                _SeasonFact(
                  Icons.route_outlined,
                  "${records.where((r) => r['key'] == cost['key']).firstOrNull?['name'] ?? 'Trajet'} · ${formatEventMoney(cost['cost'])}",
                ),
            ],
          ),
        for (final entry in entries)
          ClubCard(
            _date(entry['at']),
            icon: moto
                ? Icons.local_gas_station_outlined
                : Icons.battery_charging_full_rounded,
            children: [
              _SeasonFact(
                Icons.speed_rounded,
                "${_value(entry['odometer'], 'km')} · ${formatEventMoney(entry['cost'])}",
              ),
              _SeasonFact(
                moto ? Icons.water_drop_outlined : Icons.bolt_rounded,
                [
                  if (entry['amount'] != null)
                    _value(entry['amount'], moto ? 'L' : 'Wh', 2),
                  if (moto)
                    entry['full'] == true ? 'Plein complet' : 'Plein partiel'
                  else
                    "${entry['before']} % → ${entry['after']} %",
                ].join(' · '),
              ),
              if (entry['forecast'] != null)
                _SeasonFact(
                  Icons.route_outlined,
                  "Autonomie prévue · ${_value(entry['forecast'], 'km')}",
                ),
              TextButton.icon(
                icon: const Icon(Icons.delete_outline_rounded),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () async {
                  if (await confirmClub(
                        context,
                        'Supprimer le relevé ?',
                        "${mount['name']} · ${_date(entry['at'])} · ${formatEventMoney(entry['cost'])}. Les coûts et les moyennes seront recalculés.",
                        'Supprimer',
                        destructive: true,
                      ) &&
                      mounted) {
                    await submit({
                      'action': 'removeReading',
                      'id': entry['id'],
                    });
                  }
                },
                label: const Text('Supprimer le relevé'),
              ),
            ],
          ),
      ],
    );
  }
}
