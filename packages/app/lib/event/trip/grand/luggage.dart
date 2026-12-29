part of 'grand_trip.dart';

String gearWeight(Iterable<JsonMap> items) {
  var grams = 0, unknown = 0;
  for (final g in items) {
    final quantity = g['quantity'] as int;
    final weight = g['grams'] as int?;
    if (weight == null) {
      unknown += quantity;
    } else {
      grams += weight * quantity;
    }
  }
  if (unknown == 0) return '${_fr(grams / 1000)} kg';
  return [
    if (grams > 0) '${_fr(grams / 1000)} kg + ',
    '$unknown poids inconnu${unknown > 1 ? 's' : ''}',
  ].join();
}

const _supply = {
  'water': 'Eau',
  'food': 'Alimentation',
  'power': 'Recharge',
  'fuel': 'Carburant',
};
const _lodging = {
  'cycle': 'Abri vélo',
  'motor': 'Stationnement moto',
  'power': 'Recharge',
  'late': 'Accès tardif',
};

extension _Luggage on _GrandTripState {
  Future<void> addGear(bool personal) async {
    final fields = <String, dynamic>{
      'day': id,
      'personal': personal,
      'quantity': 1,
      'bag': '',
    };
    if (await _sheet(
          context,
          personal ? 'Ajouter à mes bagages' : 'Ajouter au matériel commun',
          'Ajouter le lot',
          (refresh) => [
            _field(fields, 'name', 'Objet'),
            _field(
              fields,
              'bag',
              'Sacoche (facultatif)',
              length: 60,
              optional: true,
            ),
            _number(fields, 'quantity', 'Quantité', min: 1, max: 100),
            _number(
              fields,
              'grams',
              'Poids unitaire en g (facultatif)',
              min: 1,
              max: 100000,
            ),
          ],
          hint: personal
              ? 'Vous seul pouvez voir cet objet.'
              : 'Chaque volontaire prend le lot entier pour la journée.',
        ) &&
        mounted) {
      await send('gear', {'gear': fields});
    }
  }

  Future<void> copyGear(bool personal) async {
    final choices = <int, String>{
      for (final d in days)
        if (d['id'] != id) d['id']: tripLabel(d['date']),
    };
    var target = choices.keys.first;
    if (await _sheet(
          context,
          'Réutiliser la liste',
          'Copier les objets',
          (refresh) => [
            Text(
              "${personal ? 'Mes bagages privés' : 'Matériel commun'} · ${tripLabel(day['date'])}",
            ),
            _select<int>(
              'Vers la journée du',
              target,
              choices,
              (v) => refresh(() => target = v),
            ),
            const Text(
              'Les objets seront ajoutés sur la journée choisie. Les porteurs du matériel commun ne sont pas repris.',
            ),
          ],
        ) &&
        mounted) {
      if (await send('copyGear', {
            'day': id,
            'target': target,
            'personal': personal,
          }) &&
          mounted) {
        showDay(target);
      }
    }
  }

  Future<void> volunteer(JsonMap item) async {
    final mine = today('gear')
        .where((g) => g['personal'] == true || g['carrier'] == data['self']);
    if (await confirmClub(
          context,
          'Je le prends',
          "${item['quantity']} × ${item['name']} · ${gearWeight([item])}\nMa charge après ajout · ${gearWeight([...mine, item])}\n${tripLabel(day['date'])}",
          'Confirmer le portage',
        ) &&
        mounted) {
      await send('take', {'id': item['id']});
    }
  }

  Widget gearCard(String name, List<JsonMap> items) {
    return ClubCard(
      name,
      children: [
        Text(gearWeight(items), style: Theme.of(context).textTheme.titleLarge),
        for (final item in items) ...[
          if (item != items.first) const Divider(height: 1),
          Text(
            [
              "${item['quantity']} × ${item['name']}",
              if ((item['bag'] ?? '') != '') item['bag'],
              gearWeight([item]),
            ].join(' · '),
          ),
          if (active)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                if (item['personal'] != true &&
                    item['carrier'] == null &&
                    (manager && data['participation'] == null ||
                        mine.any((s) => s['mine'] == 'confirmed')))
                  FilledButton.tonal(
                    onPressed: () => volunteer(item),
                    child: const Text('Je le prends'),
                  ),
                if (item['personal'] != true &&
                    item['carrier'] != null &&
                    (manager || item['carrier'] == data['self']))
                  TextButton(
                    onPressed: () => send('release', {'id': item['id']}),
                    child: const Text('À réaffecter'),
                  ),
                if (item['personal'] == true || manager)
                  TextButton(
                    onPressed: () => remove(
                      'Retirer ce lot ?',
                      "${item['name']} sera retiré pour cette journée uniquement.",
                      'removeGear',
                      item,
                    ),
                    child: const Text('Retirer'),
                  ),
              ],
            ),
        ],
      ],
    );
  }

  List<Widget> equipment() {
    final all = today('gear');
    final personal = all.where((g) => g['personal'] == true).toList();
    final shared = all.where((g) => g['personal'] != true).toList();
    final mineNow = [
      ...personal,
      ...shared.where((g) => g['carrier'] == data['self']),
    ];
    final unassigned = shared.where((g) => g['carrier'] == null).toList();
    return [
      ClubCard(
        'Matériel commun',
        icon: Icons.backpack_outlined,
        highlighted: true,
        children: [
          _figure(context, 'Ma charge · ${gearWeight(mineNow)}'),
          Text(
            "${unassigned.length} lot${unassigned.length > 1 ? 's' : ''} à répartir sur ${shared.length} · Bagages privés inclus uniquement dans ma charge.",
          ),
          if (!manager && !mine.any((s) => s['mine'] == 'confirmed'))
            const Text(
              'Confirmez votre participation à cette journée pour porter un lot.',
            ),
          if (edit) ...[
            FilledButton(
              onPressed: () => addGear(false),
              child: const Text('Ajouter un lot commun'),
            ),
            if (shared.isNotEmpty && days.length > 1)
              TextButton(
                onPressed: () => copyGear(false),
                child: const Text('Réutiliser la liste commune'),
              ),
          ],
        ],
      ),
      if (unassigned.isNotEmpty) gearCard('À répartir', unassigned),
      for (final carrier
          in shared.map((g) => g['carrier']).whereType<int>().toSet())
        gearCard(
          "Attribué · ${carrier == data['self'] ? 'Moi' : shared.firstWhere((g) => g['carrier'] == carrier)['carrierName'] ?? 'Volontaire'}",
          shared.where((g) => g['carrier'] == carrier).toList(),
        ),
      ClubCard(
        'Mes bagages',
        icon: Icons.lock_outline,
        children: [
          const Text('Cette liste est privée.'),
          if (active) ...[
            FilledButton.tonal(
              onPressed: () => addGear(true),
              child: const Text('Ajouter un objet privé'),
            ),
            if (personal.isNotEmpty && days.length > 1)
              TextButton(
                onPressed: () => copyGear(true),
                child: const Text('Réutiliser ma liste'),
              ),
          ],
        ],
      ),
      for (final bag in personal.map((g) => g['bag'] ?? '').toSet())
        gearCard(
          bag == '' ? 'Mes objets' : bag,
          personal.where((g) => (g['bag'] ?? '') == bag).toList(),
        ),
    ];
  }

  Future<void> lodging([JsonMap? old]) async {
    final form = <String, dynamic>{'day': id, ...?old};
    if (await _sheet(
          context,
          'Hébergement',
          'Enregistrer l’hébergement',
          (refresh) => [
            _field(form, 'name', 'Nom du prestataire'),
            for (final e in _lodging.entries)
              _select<int>(
                e.value,
                switch (form[e.key]) {
                  true => 1,
                  false => 2,
                  _ => 0,
                },
                {0: 'À confirmer', 1: 'Oui', 2: 'Non'},
                (v) => refresh(() => form[e.key] = v == 0 ? null : v == 1),
              ),
            const Text(
              'Cette fiche compare les services sur place. Ajoutez aussi une nuitée pour réserver les lits.',
            ),
          ],
        ) &&
        mounted) {
      await send('lodging', {'lodging': form});
    }
  }

  List<Widget> lodgings() => [
    ClubCard(
      'Comparer les hébergements',
      icon: Icons.bed_outlined,
      children: [
        if (today('lodgings').isEmpty)
          const Text('Aucun hébergement renseigné pour ce soir.'),
        if (edit)
          OutlinedButton(
            onPressed: () => lodging(),
            child: const Text('Ajouter un hébergement'),
          ),
      ],
    ),
    for (final hotel in today('lodgings'))
      ClubCard(
        hotel['name'],
        children: [
          for (final e in _lodging.entries)
            Row(
              spacing: 8,
              children: [
                Expanded(child: Text(e.value)),
                Text(switch (hotel[e.key]) {
                  true => 'Oui',
                  false => 'Non',
                  _ => 'À confirmer',
                }),
              ],
            ),
          if (edit)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => lodging(hotel),
                  child: const Text('Modifier'),
                ),
                TextButton(
                  onPressed: () => remove(
                    'Retirer cet hébergement ?',
                    "${hotel['name']} ne sera plus proposé. Les réservations restent inchangées.",
                    'removeLodging',
                    hotel,
                  ),
                  child: const Text('Retirer'),
                ),
              ],
            ),
        ],
      ),
  ];

  JsonMap coordinates(JsonMap gap) => {
    'day': id,
    'activity': gap['activity'],
    'kind': gap['kind'],
  };
  bool same(JsonMap gap, JsonMap row) =>
      row['activity'] == gap['activity'] && row['kind'] == gap['kind'];

  Future<void> need(JsonMap gap, JsonMap? current) async {
    final values = <String, dynamic>{
      if (current != null) 'km': current['meters'] / 1000,
    };
    if (await _sheet(
          context,
          'Mon autonomie',
          'Enregistrer mon besoin',
          (refresh) => [
            Text("${_activities[gap['activity']]} · ${_supply[gap['kind']]}"),
            _number(
              values,
              'km',
              'Distance maximale sans arrêt (km)',
              min: .001,
              max: 5000,
              decimal: true,
            ),
            const Text(
              'Cette déclaration est facultative. Le groupe voit la distance la plus courte et le nombre de réponses manquantes. Le garage et les historiques restent privés.',
            ),
          ],
        ) &&
        mounted) {
      await send('need', {
        'need': {...coordinates(gap), 'meters': (values['km'] * 1000).round()},
      });
    }
  }

  Future<void> stop(JsonMap gap, bool backup, [JsonMap? old]) async {
    final values = <String, dynamic>{
      ...coordinates(gap),
      'backup': backup,
      ...?old,
      if (old != null) 'km': old['meters'] / 1000,
    };
    if (await _sheet(
          context,
          backup ? 'Prévoir une alternative' : 'Ajouter une halte',
          'Enregistrer la halte',
          (refresh) => [
            Text(
              "${_activities[gap['activity']]} · ${_supply[gap['kind']]} · ${_km(gap['total'])}",
            ),
            _field(values, 'name', 'Nom de la halte'),
            _number(
              values,
              'km',
              'Kilomètre depuis le départ',
              max: gap['total'] / 1000,
              decimal: true,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Halte de repli'),
              value: values['backup'],
              onChanged: (v) => refresh(() => values['backup'] = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Vérification sur place'),
              value: values['checked'] != null,
              onChanged: (v) => refresh(
                () => values['checked'] = v
                    ? DateTime.now().millisecondsSinceEpoch
                    : null,
              ),
            ),
            if (values['checked'] != null)
              _when(
                values,
                'checked',
                'Date de vérification',
                refresh,
                dateOnly: true,
              ),
          ],
          validate: () =>
              values['checked'] != null &&
                  values['checked'] > DateTime.now().millisecondsSinceEpoch
              ? 'Indiquez une date passée.'
              : null,
        ) &&
        mounted) {
      values['meters'] = (values.remove('km') * 1000).round();
      await send('supply', {'supply': values});
    }
  }

  Widget gapCard(JsonMap gap) {
    final stops = today('supplies').where((s) => same(gap, s)).toList()
      ..sort((a, b) => (a['meters'] as int).compareTo(b['meters']));
    final current = today('needs').where((s) => same(gap, s)).firstOrNull;
    final limit = gap['limit'];
    final total = gap['total'] as int;
    final danger = limit != null && gap['longest'] > limit;
    return ClubCard(
      _supply[gap['kind']]!,
      children: [
        _figure(context, "${_km(gap['longest'])} sans halte"),
        Text("Avec replis · ${_km(gap['alternative'])} au plus"),
        if (limit != null) Text("Besoin du groupe · ${_km(limit)} au plus"),
        if (danger)
          Text(
            gap['alternative'] <= limit
                ? 'Prévoir le repli pour respecter les besoins.'
                : 'Distance trop longue, même avec les replis.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        Text(
          "${gap['missing']} ${gap['missing'] > 1 ? 'déclarations manquantes' : 'déclaration manquante'}",
        ),
        if (total > 0) ...[
          LayoutBuilder(
            builder: (ctx, box) => SizedBox(
              height: 18,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  _meter(context, 1, 1),
                  for (final s in stops)
                    Align(
                      alignment: Alignment(
                        (2 * s['meters'] / total - 1).clamp(-1, 1).toDouble(),
                        0,
                      ),
                      child: Icon(
                        s['backup'] == true ? Icons.diamond : Icons.circle,
                        size: 16,
                        color: s['backup'] == true
                            ? Theme.of(context).colorScheme.tertiary
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [const Text('Départ'), Text(_km(total))],
          ),
        ],
        for (final s in stops)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text("${_km(s['meters'])} · ${s['name']}"),
            subtitle: Text(
              "${s['backup'] == true ? 'Repli' : 'Halte'} · ${s['checked'] == null ? 'À vérifier' : clubDate(s['checked'], time: false)}",
            ),
            onTap: edit ? () => stop(gap, s['backup'], s) : null,
            trailing: edit
                ? IconButton(
                    tooltip: 'Retirer cette halte',
                    onPressed: () => remove(
                      'Retirer la halte ?',
                      s['name'],
                      'removeSupply',
                      s,
                    ),
                    icon: const Icon(Icons.delete_outline),
                  )
                : null,
          ),
        if (active) ...[
          OutlinedButton(
            onPressed: () => need(gap, current),
            child: Text(
              current == null
                  ? 'Déclarer mon besoin'
                  : "Mon besoin · ${_km(current['meters'])}",
            ),
          ),
          if (current != null)
            TextButton(
              onPressed: () => send('need', {
                'need': {...coordinates(gap), 'meters': 0},
              }),
              child: const Text('Retirer mon besoin'),
            ),
        ],
        if (edit) ...[
          TextButton(
            onPressed: () => stop(gap, false),
            child: const Text('Ajouter une halte'),
          ),
          FilledButton.tonal(
            onPressed: () => stop(gap, true),
            child: const Text('Prévoir une alternative'),
          ),
        ],
      ],
    );
  }

  List<Widget> water() {
    final gaps = today('gaps');
    return [
      ClubCard(
        'Carnet d’autonomie',
        icon: Icons.water_drop_outlined,
        highlighted: true,
        children: [
          Text(
            gaps.isEmpty
                ? 'Ajoutez un trajet avec sa distance dans Réservations pour repérer les haltes.'
                : 'Le cercle indique une halte prévue, le losange une alternative. Vérifiez les ouvertures avant de partir.',
          ),
        ],
      ),
      for (final activity in gaps.map((s) => s['activity']).toSet()) ...[
        EventSectionTitle(_activities[activity] ?? 'Groupe'),
        for (final g in gaps.where((g) => g['activity'] == activity))
          gapCard(g),
      ],
    ];
  }
}
