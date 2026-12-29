part of 'workshop_page.dart';

extension _Observations on _WorkshopState {
  Future<void> _observe([JsonMap? note]) async {
    if (!await confirmGroupStop(context, 'Observations') || !mounted) return;
    final origin = steps.isEmpty ? null : step;
    final form = GlobalKey<FormState>();
    String text = note?['text'] ?? '', kind = note?['kind'] ?? 'other';
    String activity = origin?['activity'] ?? 'moto';
    bool resolved = note?['resolved'] == true;
    final path = _lines(origin?['current']).expand((line) => line).toList();
    int? pin;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(
            note == null
                ? 'Ajouter une observation'
                : 'Actualiser l’observation',
          ),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    isExpanded: true,
                    items: [
                      for (final k in terrainKinds.entries)
                        DropdownMenuItem(value: k.key, child: Text(k.value)),
                    ],
                    onChanged: (v) => refresh(() => kind = v!),
                  ),
                  if (note == null)
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Activité concernée',
                      ),
                      initialValue: activity,
                      isExpanded: true,
                      items: [
                        for (final id in [
                          'moto',
                          'road',
                          'leisure',
                          'hybrid',
                          'gravel',
                          'mtb',
                        ])
                          DropdownMenuItem(
                            value: id,
                            child: Text(_practice(id)),
                          ),
                      ],
                      onChanged: (v) => refresh(() => activity = v!),
                    ),
                  if (note == null && path.isNotEmpty) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Situer sur le parcours'),
                      value: pin != null,
                      onChanged: (v) => refresh(() => pin = v ? 0 : null),
                    ),
                    if (pin != null) ...[
                      SizedBox(
                        width: 280,
                        child: _Preview(origin!['current'], marker: path[pin!]),
                      ),
                      Slider(
                        value: pin!.toDouble(),
                        max: (path.length - 1).toDouble(),
                        onChanged: (v) => refresh(() => pin = v.round()),
                      ),
                    ],
                  ],
                  TextFormField(
                    initialValue: text,
                    maxLength: 600,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'État du passage',
                    ),
                    validator: (s) =>
                        s!.trim().isEmpty && note?['media'] == null
                        ? 'Précisez le constat.'
                        : null,
                    onChanged: (v) => text = v,
                  ),
                  if (note != null)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Problème résolu'),
                      value: resolved,
                      onChanged: (v) => refresh(() => resolved = v),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: const Text('Confirmer le constat'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.submit({
      'action': note == null ? 'observe' : 'update',
      'kind': kind,
      'text': text.trim(),
      if (note == null) ...{
        'step': ?origin?['id'],
        'activity': activity,
        if (pin != null) 'point': path[pin!],
      } else ...{
        'id': note['id'],
        'revision': note['revision'],
        'resolved': resolved,
      },
    });
  }

  void showLocation(Point point, String label) {
    update(() => focus = point);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Text(label, style: Theme.of(ctx).textTheme.titleLarge),
              _Preview(current, marker: point),
              SelectableText(
                '${point[1].toStringAsFixed(5)}, ${point[0].toStringAsFixed(5)}',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget observations() {
    final items = _rows(data['notes'])
        .where(
          (n) =>
              n['step'] == null || steps.isNotEmpty && n['step'] == step['id'],
        )
        .toList();
    final now = DateTime.now().millisecondsSinceEpoch;
    final available = steps.isNotEmpty && data['phase'] != 'Cancelled';
    return ClubList(
      children: [
        ClubCard(
          'État des chemins',
          icon: Icons.landscape_outlined,
          highlighted: true,
          children: [
            const Text(
              'Un constat décrit le terrain à une date donnée. Même résolu, il ne vaut pas autorisation de passage.',
            ),
            if (steps.isNotEmpty) _Preview(current, marker: focus),
            if (available)
              FilledButton.icon(
                onPressed: () => _observe(),
                icon: const Icon(Icons.add_location_alt_outlined),
                label: const Text('Ajouter une observation'),
              ),
            if (items.isEmpty) const Text('Aucun constat pour cette étape.'),
          ],
        ),
        for (final n in items)
          ClubCard(
            '${terrainKinds[n['kind']] ?? "Constat"} · ${_practice(n['activity'])}',
            icon: Icons.flag_outlined,
            children: [
              Text(
                '${n['source'] == "terrain" ? "Reconnaissance" : "Club"} · ${n['author']}\n${_date(n['at'])}',
              ),
              if (n['text'] != '') Text(n['text']),
              Text(
                n['resolved'] == true
                    ? 'Résolu · accès à vérifier'
                    : n['expires'] <= now
                    ? 'À vérifier de nouveau'
                    : 'À revoir le ${_date(n['expires'], short: true)}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.tertiary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (n['point'] != null && steps.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => showLocation(
                    _point(n['point']),
                    terrainKinds[n['kind']] ?? 'Constat',
                  ),
                  icon: const Icon(Icons.place_outlined),
                  label: const Text('Situer sur la carte'),
                ),
              if (n['media'] != null)
                OutlinedButton(
                  onPressed: () => readFile(() async {
                    final bytes = await widget.bytes("media/${n['id']}");
                    if (mounted) {
                      await reviewFieldMedia(context, n['media'], bytes);
                    }
                  }),
                  child: Text(
                    n['media'] == 'photo' ? 'Voir la photo' : 'Écouter le mémo',
                  ),
                ),
              if (available)
                TextButton(
                  onPressed: () => _observe(n),
                  child: const Text('Actualiser l’observation'),
                ),
            ],
          ),
      ],
    );
  }
}
