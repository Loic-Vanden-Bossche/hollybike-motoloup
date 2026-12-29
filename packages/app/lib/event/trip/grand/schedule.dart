part of 'grand_trip.dart';

extension _Timetable on _GrandTripState {
  Future<void> limit(List<JsonMap> tickets) async {
    var ticket = tickets.first;
    final form = <String, dynamic>{'limit': ticket['start'], 'margin': 15};
    if (await _sheet(
          context,
          'Fixer une heure limite',
          'Calculer le départ',
          (refresh) => [
            _select<int>(
              'Train ou bac',
              ticket['id'],
              {for (final t in tickets) t['id']: _slotName(t)},
              (v) => refresh(() {
                ticket = tickets.firstWhere((s) => s['id'] == v);
                form['limit'] = ticket['start'];
              }),
            ),
            Text("Horaire prévu\n${_span(ticket)}"),
            _when(
              form,
              'limit',
              'Heure limite',
              refresh,
              offset: ticket['offset'],
            ),
            _number(form, 'margin', 'Marge de sécurité (min)', max: 1440),
          ],
          hint: 'Simulation des horaires du groupe. Les billets et les rendez-vous ne seront pas modifiés.',
          validate: () =>
              form['limit'] < day['start'] - 86400000 ||
                  form['limit'] > day['finish'] + 86400000
              ? 'Choisissez une heure proche de la journée sélectionnée.'
              : null,
        ) &&
        mounted) {
      await simulate({
        'action': 'clock',
        'id': ticket['id'],
        ...form,
      }, (value) => timings = value);
    }
  }

  List<Widget> clock() {
    final tickets = slots
        .where((s) => s['kind'] == 'ferry' || s['kind'] == 'train')
        .toList();
    final plans = timings == null ? <JsonMap>[] : rows(timings!, 'plans');
    return [
      ClubCard(
        'Calcul à rebours',
        icon: Icons.schedule_rounded,
        highlighted: true,
        children: [
          if (tickets.isEmpty) ...[
            const Text(
              'Aucun train ou bac prévu ce jour. Les horaires se calculent à partir des liaisons et des pauses du programme.',
            ),
            if (edit)
              OutlinedButton(
                onPressed: () => service(transfer: true),
                child: const Text('Ajouter une liaison'),
              ),
          ] else ...[
            Text(
              "${tickets.length} liaison${tickets.length > 1 ? 's' : ''} · Les dates et heures sont locales à chaque étape.",
            ),
            FilledButton(
              onPressed: busy ? null : () => limit(tickets),
              child: const Text('Fixer une heure limite'),
            ),
            if (plans.length == 1 && plans.first['margin'] < 0)
              const Text(
                'Aucune autre liaison de même type avec le même point de reprise ce jour.',
              ),
          ],
        ],
      ),
      for (final (i, p) in plans.indexed)
        ClubCard(
          i == 0 ? p['name'] : "Alternative $i · ${p['name']}",
          children: [
            const Text('Départ au plus tard'),
            _figure(context, _time(p['start'], day['offset'], full: true)),
            Text(
              p['margin'] < 0
                  ? "${-p['margin']} min de retard au départ prévu"
                  : "Marge restante · ${p['margin']} min",
              style: TextStyle(
                color: p['margin'] < 0
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.secondary,
              ),
            ),
            for (final leg in rows(p, 'steps')) ...[
              const Divider(height: 1),
              Text("${_time(leg['start'], leg['offset'])} · ${leg['name']}"),
              Text(
                "${_duration(leg['minutes'])} + ${leg['pause']} min de pause",
              ),
            ],
            const Divider(height: 1),
            Text(
              "Embarquement · ${_time(p['limit'], p['offset'], full: true)}",
            ),
            Text(
              "À destination · ${_time(p['arrival'], p['endOffset'], full: true)}",
            ),
            if ((p['affected'] as List).isNotEmpty)
              Text("Réservations à revoir · ${p['affected'].join(', ')}"),
          ],
        ),
    ];
  }

  Future<void> duplicate() async {
    final tomorrow = DateTime.now().add(const Duration(days: 7));
    final fields = <String, dynamic>{'first': tomorrow.millisecondsSinceEpoch};
    String date() =>
        tripDate(DateTime.fromMillisecondsSinceEpoch(fields['first']));
    if (!await _sheet(
          context,
          'Nouveau brouillon privé',
          'Créer le brouillon',
          (refresh) => [
            _when(fields, 'first', 'Premier jour', refresh, dateOnly: true),
            const Text(
              'Vérifiez les dates et les étapes avant toute publication. La sortie d’origine restera intacte.',
            ),
          ],
          validate: () => date().compareTo(tripDate(DateTime.now())) <= 0
              ? 'Choisissez une date future.'
              : null,
        ) ||
        !mounted) {
      return;
    }
    if (await send('reuse', {'date': date()}) && mounted) {
      await WidgetsBinding.instance.endOfFrame;
      if (mounted && data['created'] != null) {
        widget.openDraft?.call(context, data['created']);
      }
    }
  }

  List<Widget> reuse() => [
    ClubCard(
      'Réutiliser le voyage',
      icon: Icons.content_copy_rounded,
      highlighted: true,
      children: [
        const Text(
          'Avant de repartir, vérifiez les horaires, les itinéraires et les prestataires. Les noms des participants, affectations, documents, réservations, liens de proches et règlements sont exclus.',
        ),
        if (data['created'] != null)
          FilledButton(
            onPressed: () => widget.openDraft?.call(context, data['created']),
            child: const Text('Ouvrir mon brouillon'),
          ),
        if (model == null)
          FilledButton.tonal(
            onPressed: busy
                ? null
                : () => simulate({
                    'action': 'template',
                  }, (value) => model = value),
            child: const Text('Créer un modèle de voyage'),
          ),
      ],
    ),
    if (model != null) ...[
      for (final d in rows(model!, 'days'))
        ClubCard(
          "Jour ${d['number']} · ${d['steps']} étape${d['steps'] > 1 ? 's' : ''}",
          children: [
            for (final s in rows(d, 'services'))
              Text(
                "${minuteText(s['minutes'])} · ${_kinds[s['kind']]} · ${_duration(s['duration'])}${s['kind'] == 'ride' ? ' · ${_activities[s['activity']]}' : ''}",
              ),
            if ((d['checks'] ?? 0) > 0)
              Text(
                "Notes de terrain à vérifier · ${d['checks']}\nSeuls le type et l’emplacement sont repris.",
              ),
            if ((d['providers'] as List).isNotEmpty)
              Text("À vérifier · ${d['providers'].join(', ')}"),
          ],
        ),
      FilledButton(
        onPressed: duplicate,
        child: const Text('Choisir les dates'),
      ),
    ],
  ];
}
