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
  Future<void> cycle([JsonMap? profile]) async {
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
      validate: () =>
          profile == null &&
              cycles.containsKey("c:${b['activity']}:${b['name']}")
          ? 'Cette monture existe déjà.'
          : null,
    );
    if (!ok || !mounted) return;
    b['key'] = "c:${b['activity']}:${b['name']}";
    if (b['electric'] != true) {
      b.remove('capacity');
      b.remove('estimate');
    }
    if (await submit({'action': 'bike', 'bike': b}) && mounted) {
      update(() => bike = b['key']);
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
                  TextButton(
                    onPressed: () => update(() {
                      bike = b['key'];
                      tab = 'Composants';
                    }),
                    child: const Text('Composants'),
                  ),
                  if (b['electric'] == true || b['activity'] == 'moto')
                    TextButton(
                      onPressed: () => update(() {
                        bike = b['key'];
                        tab = 'Consommation';
                      }),
                      child: const Text('Consommation'),
                    ),
                ],
              ),
          ],
        ),
    ],
  );

  Future<void> component(String action, String initial, [JsonMap? item]) async {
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
        if (item != null) Text("${item['name']} · ${bikeNames[initial]}"),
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
          Text(
            "La pièce passe de ${bikeNames[initial]} à ${bikeNames[model['bike']]}. Son historique, ses factures et ses seuils la suivent. L’usage est recalculé selon la monture au départ de chaque activité.",
          ),
        if (action == 'retire')
          const Text(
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
      validate: () =>
          item != null && action != 'service' && model['at'] <= item['since']
          ? 'Choisissez une date après la dernière pose.'
          : null,
    );
    if (!ok || !mounted) return;
    if (model['km'] != null) model['limitMeters'] = model['km'] * 1000;
    if (model['euros'] != null) model['cost'] = _cents(model['euros']);
    model.remove('km');
    model.remove('euros');
    if (await submit({'action': action, ...model}) && mounted) {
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
            ),
            FilledButton(
              onPressed: () => component('part', current),
              child: const Text('Ajouter une pièce'),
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
            children: [
              Text(
                "${_parts[p['kind']]} · ${names[current]} depuis le ${_date(p['since'], day: true)}",
              ),
              Text(
                "${_km(p['meters'])} · ${_time(p['seconds'])}",
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (p['limitMeters'] != null)
                _gauge(
                  'Kilométrage',
                  p['meters'],
                  p['limitMeters'],
                  _km(p['limitMeters']),
                ),
              if (p['limitHours'] != null)
                _gauge(
                  'Durée',
                  p['seconds'],
                  p['limitHours'] * 3600,
                  "${p['limitHours']} h",
                ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Historique et factures'),
                children: [
                  for (final m in _list(p['moves']))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(names[m['bike']] ?? 'Monture précédente'),
                      subtitle: Text(_date(m['at'])),
                    ),
                  for (final s in _list(p['services']))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s['text']),
                      subtitle: Text(
                        [
                          _date(s['at']),
                          if (s['cost'] != null) formatEventMoney(s['cost']),
                          if (s['invoice'] != null) s['invoice'],
                        ].join(' · '),
                      ),
                    ),
                  if (p['until'] != null)
                    Text("Retirée le ${_date(p['until'])}"),
                ],
              ),
              if (!archived) ...[
                OutlinedButton(
                  onPressed: () => component('service', current, p),
                  child: const Text('Ajouter une intervention'),
                ),
                if (names.length > 1)
                  TextButton(
                    onPressed: () => component('move', current, p),
                    child: const Text('Transférer cette pièce'),
                  ),
                TextButton(
                  onPressed: () => component('retire', current, p),
                  child: const Text('Retirer la pièce'),
                ),
              ],
            ],
          ),
      ],
    );
  }

  Widget _gauge(String label, int used, int limit, String end) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Text('$label · $end${used >= limit ? " · Échéance atteinte" : ""}'),
      LinearProgressIndicator(
        value: (used / limit).clamp(0, 1),
        borderRadius: BorderRadius.circular(8),
      ),
    ],
  );
  Widget emptyGear(String message) => ClubList(
    children: [
      ClubCard(
        'Mes montures',
        children: [
          Text(message),
          FilledButton(
            onPressed: () => update(() => tab = 'Matériel'),
            child: const Text('Ouvrir le matériel'),
          ),
        ],
      ),
    ],
  );

  Future<void> addReading(JsonMap mount) async {
    final moto = mount['activity'] == 'moto';
    final model = <String, dynamic>{
      'id': 0,
      'bike': mount['key'],
      'at': DateTime.now().millisecondsSinceEpoch,
      'full': moto,
    };
    final ok = await _edit(
      context,
      'Ajouter un relevé',
      'Enregistrer le relevé',
      (refresh) => [
        Text(mount['name']),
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
          'Autonomie prévue au départ (km, facultatif)',
          decimal: true,
          optional: true,
          max: 50000,
        ),
      ],
      validate: () => !moto && model['before'] >= model['after']
          ? 'Le niveau après recharge doit augmenter.'
          : null,
    );
    if (!ok || !mounted) return;
    model['cost'] = _cents(model.remove('euros'));
    await submit({'action': 'reading', 'reading': model});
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
            ),
            Text(
              "Dépenses · ${formatEventMoney(stats?['spent'] ?? 0)}",
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (stats?['rate'] != null) ...[
              Text(
                "${_value(stats!['rate'], unit, 2)} · ${stats['count']} relevés sur ${_value(stats['distance'], 'km')}",
              ),
              Text("Autonomie estimée · ${_value(stats['range'], 'km')}"),
              if (stats['delta'] != null)
                Text(
                  "Écart avec la prévision · ${_delta(0, stats['delta'], 'km')}",
                ),
              OutlinedButton(
                onPressed: () async {
                  if (await _confirm(
                        context,
                        'Ajuster le profil ?',
                        "${mount['name']} · ${_value(mount['estimate'], unit, 2)} → ${_value(stats['rate'], unit, 2)}. L’historique reste inchangé.",
                        'Confirmer',
                      ) &&
                      mounted) {
                    await submit({'action': 'adjust', 'bike': mount});
                  }
                },
                child: const Text('Ajuster le profil'),
              ),
            ] else
              Text(
                moto
                    ? 'Le calcul attend deux pleins complets. Les pleins partiels entre les deux seront inclus.'
                    : 'Le calcul demande des recharges avec les quantités d’énergie connues et une distance parcourue.',
              ),
            FilledButton(
              onPressed: () => addReading(mount),
              child: const Text('Ajouter un relevé'),
            ),
          ],
        ),
        if (_list(stats?['trips']).isNotEmpty)
          ClubCard(
            'Coût estimé par trajet',
            children: [
              for (final cost in _list(stats?['trips']))
                Text(
                  "${records.where((r) => r['key'] == cost['key']).firstOrNull?['name'] ?? 'Trajet'} · ${formatEventMoney(cost['cost'])}",
                ),
            ],
          ),
        for (final entry in entries)
          ClubCard(
            _date(entry['at']),
            children: [
              Text(
                "${_value(entry['odometer'], 'km')} · ${formatEventMoney(entry['cost'])}",
              ),
              Text(
                "${_value(entry['amount'], moto ? 'L' : 'Wh', 2)} · ${moto ? (entry['full'] == true ? 'Plein complet' : 'Plein partiel') : '${entry['before']} → ${entry['after']} %'}",
              ),
              TextButton(
                onPressed: () async {
                  if (await _confirm(
                        context,
                        'Supprimer le relevé ?',
                        'Les coûts et les moyennes seront recalculés.',
                        'Supprimer',
                      ) &&
                      mounted) {
                    await submit({
                      'action': 'removeReading',
                      'id': entry['id'],
                    });
                  }
                },
                child: const Text('Supprimer'),
              ),
            ],
          ),
      ],
    );
  }
}
