part of 'grand_trip.dart';

String _capacity(JsonMap s) {
  final capacity = s['capacity'];
  return "${s['confirmed']}${capacity == null ? '' : ' sur $capacity'} confirmé${s['confirmed'] > 1 ? 's' : ''} · ${s['offered']} option${s['offered'] > 1 ? 's' : ''} · ${s['waiting']} en attente";
}

String _slotName(JsonMap s) =>
    "${DateFormat('EEE d MMM', 'fr_FR').format(_wall(s['start'], s['offset']))} · ${_time(s['start'], s['offset'])} · ${s['name']}";
String? checkParticipation(
  List<JsonMap> services,
  int first,
  int last,
  Set<int> selected,
) {
  final start = services.indexWhere((s) => s['id'] == first),
      end = services.indexWhere((s) => s['id'] == last);
  if (start < 0 || end < start) {
    return 'La fin de votre séjour doit suivre votre arrivée.';
  }
  if (selected.isEmpty) return 'Cochez au moins une prestation.';
  for (final (i, s) in services.indexed) {
    if (selected.contains(s['id']) &&
        (i < start || i > end || s['end'] > services[end]['end'])) {
      return "« ${s['name']} » est ${i < start ? 'avant votre arrivée' : 'après votre départ'}. Modifiez les bornes ou décochez cette prestation.";
    }
  }
  return null;
}

String _recap(List<JsonMap> chosen) {
  final meals = chosen.where((s) => s['kind'] == 'meal').length;
  final nights = chosen.where((s) => s['kind'] == 'stay').length;
  return '${chosen.length} prestation${chosen.length > 1 ? 's' : ''} · $meals repas · $nights nuit${nights > 1 ? 's' : ''}';
}

extension _Slots on _GrandTripState {
  Future<void> choose() async {
    final revision = data['revision'];
    final old = pendingChoice ?? data['participation'];
    final items = services;
    final labels = <int, String>{for (final s in items) s['id']: _slotName(s)};
    int first = old?['from'] ?? labels.keys.first,
        last = old?['to'] ?? labels.keys.last;
    final selected = <int>{
      if (pendingChoice != null)
        ...(pendingChoice!['services'] as List).cast<int>()
      else
        for (final s in items)
          if (s['mine'] != null) s['id'],
    };
    List<JsonMap> chosen() =>
        items.where((s) => selected.contains(s['id'])).toList();
    if (!await _sheet(
          context,
          'Choisir mes étapes',
          'Vérifier ma participation',
          (refresh) => [
            _select<int>(
              'Je rejoins le groupe à',
              first,
              labels,
              (v) => refresh(() => first = v),
            ),
            _select<int>(
              'Ma dernière étape',
              last,
              labels,
              (v) => refresh(() => last = v),
            ),
            const Text(
              'Cochez les trajets, repas et nuitées souhaités entre ces deux bornes, étapes comprises. Une prestation complète vous place en attente.',
            ),
            for (final d in days)
              if (items.any((s) => s['day'] == d['id'])) ...[
                EventSectionTitle(tripLabel(d['date'])),
                for (final s in items.where((s) => s['day'] == d['id']))
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: selected.contains(s['id']),
                    title: Text(s['name']),
                    subtitle: Text(
                      "${_span(s)} · ${_kinds[s['kind']]}\n${_capacity(s)}",
                    ),
                    onChanged: (v) => refresh(() {
                      if (v == true) {
                        selected.add(s['id']);
                      } else {
                        selected.remove(s['id']);
                      }
                    }),
                  ),
              ],
            Text(_recap(chosen())),
          ],
          validate: () => checkParticipation(items, first, last, selected),
          review: () {
            final dropped = items
                .where((s) => s['mine'] != null && !selected.contains(s['id']))
                .map((s) => s['name']);
            return confirmClub(
              context,
              'Ma participation',
              [
                'De ${labels[first]}',
                'À ${labels[last]}',
                _recap(chosen()),
                if (dropped.isNotEmpty)
                  'Places libérées · ${dropped.join(', ')}',
                'Les disponibilités seront vérifiées à la confirmation.',
              ].join('\n'),
              'Confirmer mes choix',
            );
          },
        ) ||
        !mounted) {
      return;
    }
    final choice = <String, dynamic>{
      'from': first,
      'to': last,
      'services': [for (final s in chosen()) s['id']],
    };
    final saved = await send('join', {'participation': choice});
    if (!mounted) return;
    pendingChoice = !saved && data['revision'] == revision ? choice : null;
    focus('Ma participation');
  }

  Future<void> _answer(JsonMap s, bool accept) async {
    if (await confirmClub(
          context,
          accept ? 'Accepter la place ?' : 'Refuser cette place ?',
          "${_slotName(s)}\n${accept ? 'La prestation sera confirmée.' : 'Seule cette place sera libérée.'} Les autres réservations ne changent pas.",
          accept ? 'Accepter' : 'Refuser',
        ) &&
        mounted) {
      await send(accept ? 'accept' : 'decline', {'id': s['id']});
    }
  }

  List<Widget> participation() {
    final joined = services.where((s) => s['mine'] != null).toList();
    return [
      ClubCard(
        'Ma participation',
        icon: Icons.event_available_outlined,
        highlighted: true,
        children: [
          if (joined.isNotEmpty) ...[
            _figure(context, _recap(joined)),
            for (final key in ['from', 'to'])
              if (services
                      .where((s) => s['id'] == data['participation']?[key])
                      .firstOrNull
                  case final s?)
                Text(
                  "${key == 'from' ? 'Arrivée' : 'Dernière étape'} · ${_slotName(s)}",
                ),
            const Text(
              'Les places en attente ou proposées restent à confirmer.',
            ),
          ] else
            Text(
              services.isEmpty
                  ? 'Le club n’a pas encore ouvert les réservations.'
                  : 'Choisissez vos dates et ce que vous réservez à chaque étape.',
            ),
          if (active && pendingChoice != null)
            const Text(
              'Envoi non confirmé. Rouvrez vos choix pour vérifier votre saisie avant de réessayer.',
            ),
          if (active && services.isNotEmpty)
            FilledButton(
              onPressed: choose,
              child: const Text('Choisir mes étapes'),
            ),
        ],
      ),
      for (final s in joined)
        ClubCard(
          _slotName(s),
          children: [
            _line(context, s),
            if (active && s['mine'] == 'offered') ...[
              if (s['expires'] != null)
                Text("À confirmer avant le ${clubDate(s['expires'])}"),
              FilledButton(
                onPressed: () => _answer(s, true),
                child: const Text('Accepter la place'),
              ),
              TextButton(
                onPressed: () => _answer(s, false),
                child: const Text('Refuser cette place'),
              ),
            ],
          ],
        ),
      if (active && data['participation'] != null)
        TextButton(
          onPressed: () async {
            if (await confirmClub(
                  context,
                  'Libérer toutes les places ?',
                  'Vos réservations et vos demandes en attente seront retirées. Le matériel commun que vous portiez sera à répartir. Votre inscription à la sortie restera active.',
                  'Tout libérer',
                  destructive: true,
                ) &&
                mounted) {
              await send('leave');
            }
          },
          child: const Text('Retirer ma participation au voyage'),
        ),
    ];
  }

  Future<void> service({
    JsonMap? slot,
    JsonMap? booking,
    bool transfer = false,
  }) async {
    const modes = ['train', 'ferry', 'walk', 'luggage'];
    final first = day['start'] as int, last = day['finish'] as int;
    final start = (booking?['at'] as int? ?? first).clamp(first, last);
    final kind =
        slot?['kind'] ??
        switch (booking?['kind']) {
          'food' => 'meal',
          'stay' => 'stay',
          'other' => 'activity',
          _ => transfer ? 'train' : 'ride',
        };
    final fields = <String, dynamic>{
      'name': slot?['name'] ?? booking?['name'] ?? '',
      'kind': kind,
      'start': slot?['start'] ?? start,
      'end': slot?['end'] ?? math.min(start + 3600000, data['to'] as int),
      'offset': slot?['offset'] ?? day['offset'],
      'endOffset': slot?['endOffset'] ?? day['endOffset'],
      'activity': slot?['activity'] ?? data['activity'],
      'destination': slot?['destination'] ?? '',
      'km': slot == null ? null : slot['meters'] / 1000,
      'capacity': slot?['capacity'],
      'deadline': slot?['deadline'],
      'step': slot?['step'] ?? 0,
      'pause': slot?['pause'] ?? 0,
      'booking': slot?['booking'] ?? booking?['name'],
    };
    final steps = rows(data, 'steps');
    if (!steps.any((s) => s['id'] == fields['step'])) fields['step'] = 0;
    final kinds = transfer
        ? Map<String, String>.fromEntries(
            _kinds.entries.where((e) => modes.contains(e.key)),
          )
        : _kinds;
    bool travel() => modes.contains(fields['kind']) || fields['kind'] == 'ride';
    if (!await _sheet(
          context,
          slot != null
              ? 'Modifier la prestation'
              : transfer
              ? 'Ajouter une liaison'
              : 'Ajouter une prestation',
          'Enregistrer la prestation',
          (refresh) => [
            _select<String>(
              'Type',
              fields['kind'],
              kinds,
              (v) => refresh(() => fields['kind'] = v),
            ),
            _field(fields, 'name', 'Nom de la prestation'),
            if (fields['kind'] == 'ride') ...[
              _select<int>(
                'Étape du parcours',
                fields['step'],
                {
                  0: 'Sans parcours',
                  for (final item in steps) item['id']: item['name'],
                },
                (v) => refresh(() {
                  fields['step'] = v;
                  if (v != 0) {
                    fields['activity'] = steps.firstWhere(
                      (s) => s['id'] == v,
                    )['activity'];
                  }
                }),
              ),
              _select<String>(
                'Pratique',
                fields['activity'],
                _activities,
                (v) => refresh(() => fields['activity'] = v),
              ),
            ],
            _when(fields, 'start', 'Début', refresh, offset: fields['offset']),
            if (travel())
              _zoneChoice(
                fields,
                'offset',
                'start',
                'Fuseau du départ',
                refresh,
              ),
            _when(fields, 'end', 'Fin', refresh, offset: fields['endOffset']),
            if (travel()) ...[
              _zoneChoice(
                fields,
                'endOffset',
                'end',
                'Fuseau de l’arrivée',
                refresh,
              ),
              _number(
                fields,
                'km',
                'Distance (km)',
                decimal: true,
                max: 5000,
                min: .001,
              ),
              _field(
                fields,
                'destination',
                'Point de reprise',
                optional: fields['kind'] == 'ride',
                length: 160,
              ),
            ],
            _number(fields, 'pause', 'Pause supplémentaire (min)', max: 1440),
            _number(
              fields,
              'capacity',
              'Places (vide si illimité)',
              min: 1,
              max: 10000,
              optional: true,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Date limite de réservation'),
              value: fields['deadline'] != null,
              onChanged: (v) => refresh(
                () => fields['deadline'] = v ? fields['start'] : null,
              ),
            ),
            if (fields['deadline'] != null)
              _when(
                fields,
                'deadline',
                'Clôture',
                refresh,
                offset: fields['offset'],
              ),
            _field(
              fields,
              'booking',
              'Réservation collective (facultatif)',
              optional: true,
            ),
            const Text(
              'Ce libellé est visible des participants. Gardez les références privées dans Mes documents.',
            ),
          ],
          hint:
              "Début le ${tripLabel(day['date'])} entre ${_time(first, day['offset'])} et ${_time(last, day['endOffset'])}.",
          review: slot == null
              ? null
              : () => confirmClub(
                  context,
                  'Vérifier les réservations',
                  "${slot['name']} · ${_capacity(slot)}\nNouvel horaire · ${_span(fields)}\nVérifiez aussi les autres étapes et les réservations auprès des prestataires.",
                  'Confirmer',
                ),
          validate: () {
            if (fields['start'] < first || fields['start'] > last) {
              return 'Le départ doit être compris dans les heures de la journée.';
            }
            if (fields['end'] <= fields['start'] ||
                fields['end'] > data['to']) {
              return 'Choisissez une arrivée après le départ et avant la fin du voyage.';
            }
            if (fields['kind'] == 'ride' &&
                fields['step'] != 0 &&
                steps.firstWhere(
                      (s) => s['id'] == fields['step'],
                    )['activity'] !=
                    fields['activity']) {
              return 'Choisissez la pratique de cette étape ou un trajet sans parcours.';
            }
            if (slot != null &&
                rows(slot, 'members').isNotEmpty &&
                (fields['kind'] != slot['kind'] ||
                    fields['activity'] != slot['activity'] ||
                    fields['step'] != (slot['step'] ?? 0))) {
              return 'Des inscrits ont déjà choisi cette prestation. Gardez le type, la pratique et le parcours.';
            }
            if (fields['deadline'] != null &&
                fields['deadline'] > fields['start']) {
              return 'Choisissez une clôture au plus tard au départ.';
            }
            if (slot != null &&
                fields['capacity'] != null &&
                fields['capacity'] < slot['confirmed'] + slot['offered']) {
              return 'Des places sont déjà confirmées ou proposées.';
            }
            return null;
          },
        ) ||
        !mounted) {
      return;
    }
    final distance = fields.remove('km') as num?;
    if (fields['kind'] != 'ride' || fields['step'] == 0) fields['step'] = null;
    if (fields['booking'] == '') fields['booking'] = null;
    await send('service', {
      'service': {
        ...fields,
        'id': slot?['id'] ?? 0,
        'day': id,
        'meters': travel() ? ((distance ?? 0) * 1000).round() : 0,
      },
    });
  }

  Future<void> offer(JsonMap service, JsonMap first) async {
    final until = service['deadline'] ?? service['start'];
    final now = DateTime.now().millisecondsSinceEpoch;
    final form = <String, dynamic>{
      'expires': math.min(until as int, now + 86400000),
    };
    if (await _sheet(
          context,
          'Proposer la place',
          'Envoyer la proposition',
          (refresh) => [
            _figure(context, first['name']),
            Text(
              "${_slotName(service)}\nPremier membre en attente. La proposition ne concerne que cette prestation.",
            ),
            _when(
              form,
              'expires',
              'Réponse avant le',
              refresh,
              offset: service['offset'],
            ),
          ],
          validate: () => form['expires'] <= now || form['expires'] > until
              ? 'Choisissez une échéance future avant le ${clubDate(until)}.'
              : null,
        ) &&
        mounted) {
      await send('offer', {'id': service['id'], 'expires': form['expires']});
    }
  }

  Widget _booking(JsonMap s) {
    final members = rows(s, 'members');
    final first = members.where((m) => m['state'] == 'waiting').firstOrNull;
    final capacity = s['capacity'] as int?;
    final total = (s['confirmed'] as int) + (s['offered'] as int);
    final before =
        DateTime.now().millisecondsSinceEpoch < (s['deadline'] ?? s['start']);
    return ClubCard(
      s['name'],
      icon: _icons[s['kind']],
      children: [
        Text("${_kinds[s['kind']]} · ${_span(s)}"),
        if (s['meters'] > 0)
          Text(
            "${_km(s['meters'])} · ${s['kind'] == 'ride' ? _activities[s['activity']] : 'Hors kilomètres roulés'}",
          ),
        if ((s['destination'] ?? '') != '')
          Text("Reprise · ${s['destination']}"),
        if (s['booking'] != null) Text("Réservation · ${s['booking']}"),
        if (capacity != null) _meter(context, total, capacity),
        Text(_capacity(s)),
        if (s['deadline'] != null)
          Text("Clôture · ${_time(s['deadline'], s['offset'], full: true)}"),
        if (s['mine'] != null) Text("Mon choix · ${_status[s['mine']]}"),
        if (manager && members.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Détail des places'),
            children: [
              for (final m in members)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m['name']),
                  subtitle: Text(
                    [
                      _status[m['state']]!,
                      if (m['expires'] != null) clubDate(m['expires']),
                    ].join(' · '),
                  ),
                ),
            ],
          ),
        if (edit) ...[
          if (before && first != null && (capacity == null || total < capacity))
            FilledButton(
              onPressed: () => offer(s, first),
              child: const Text('Proposer la place'),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: () => service(slot: s),
                child: const Text('Modifier'),
              ),
              if (members.isEmpty)
                TextButton(
                  onPressed: () => remove(
                    'Retirer la prestation ?',
                    "${s['name']} · ${_capacity(s)}\nLes autres prestations restent inchangées.",
                    'removeService',
                    s,
                  ),
                  child: const Text('Retirer'),
                ),
            ],
          ),
        ],
      ],
    );
  }

  List<Widget> reservations() {
    final notes = rows(
      day,
      'bookings',
    ).where((b) => !slots.any((s) => s['booking'] == b['name']));
    return [
      ClubCard(
        'Réservations et liaisons',
        icon: Icons.confirmation_number_outlined,
        highlighted: true,
        children: [
          if (slots.isEmpty)
            const Text('Aucune prestation pour cette journée.'),
          if (edit) ...[
            FilledButton(
              onPressed: () => service(),
              child: const Text('Ajouter une prestation'),
            ),
            OutlinedButton(
              onPressed: () => service(transfer: true),
              child: const Text('Ajouter une liaison'),
            ),
            if (notes.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Depuis une réservation'),
                children: [
                  for (final b in notes)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(b['name']),
                      trailing: const Icon(Icons.add),
                      onTap: () => service(booking: b),
                    ),
                ],
              ),
          ],
          if (active && services.isNotEmpty)
            TextButton(
              onPressed: choose,
              child: const Text('Choisir mes étapes'),
            ),
        ],
      ),
      for (final s in slots) _booking(s),
      ...lodgings(),
    ];
  }
}
