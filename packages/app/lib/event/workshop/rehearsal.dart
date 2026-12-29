part of 'workshop_page.dart';

class _Rehearsal extends StatefulWidget {
  final List<JsonMap> steps;
  final int start;
  final Future<JsonMap> Function(JsonMap) simulate;
  const _Rehearsal({
    required this.steps,
    required this.start,
    required this.simulate,
  });
  @override
  State<_Rehearsal> createState() => _RehearsalState();
}

class _RehearsalState extends State<_Rehearsal> {
  List<JsonMap> groups = [];
  bool busy = false;
  String? error;
  Future<void> run([List<JsonMap>? edits]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.simulate({
        'action': 'simulate',
        if (edits != null)
          'groups': [for (final g in edits) Map.of(g)..remove('legs')],
      });
      if (mounted) setState(() => groups = _rows(result['groups']));
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Simulation indisponible. Vérifiez vos groupes et la connexion.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([JsonMap? group]) async {
    final values = <String, dynamic>{
      'name': '',
      'offset': 0,
      'speed': 22,
      'autonomy': 80,
      'extraPause': 0,
      ...?group,
    };
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          group == null ? 'Ajouter un groupe' : 'Adapter les horaires',
        ),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Groupe'),
                  initialValue: values['name'],
                  maxLength: 100,
                  validator: (s) =>
                      s == null ||
                          s.trim().isEmpty ||
                          groups.any(
                            (g) =>
                                g != group &&
                                g['name'].toString().toLowerCase() ==
                                    s.trim().toLowerCase(),
                          )
                      ? 'Choisissez un nom distinct'
                      : null,
                  onSaved: (s) => values['name'] = s!.trim(),
                ),
                for (final (key, label, min, max) in const [
                  ('offset', 'Décalage (min)', -1440, 1440),
                  ('speed', 'Allure (km/h)', 4, 140),
                  ('autonomy', 'Autonomie (km)', 1, 1500),
                  ('extraPause', 'Pause en plus (min)', 0, 240),
                ])
                  TextFormField(
                    decoration: InputDecoration(labelText: label),
                    initialValue: values[key].toString(),
                    keyboardType: TextInputType.numberWithOptions(
                      signed: min < 0,
                    ),
                    validator: (s) {
                      final n = int.tryParse(s ?? '');
                      return n == null || n < min || n > max
                          ? 'De $min à $max'
                          : null;
                    },
                    onSaved: (s) => values[key] = int.parse(s!),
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
              if (form.currentState!.validate()) {
                form.currentState!.save();
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Recalculer'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await run([
        for (final g in groups)
          if (g == group) values else g,
        if (group == null) values,
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final legs = <JsonMap>[
      for (final g in groups)
        for (final l in _rows(g['legs'])) {...l, 'group': g},
    ]..sort((a, b) => (a['start'] as int).compareTo(b['start']));
    return ClubList(
      children: [
        ClubCard(
          'Aperçu de la journée',
          icon: Icons.schedule_rounded,
          highlighted: true,
          children: [
            Text(
              'Départ le ${_date(widget.start)}. Testez vos horaires sans changer le programme.',
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (busy) const LinearProgressIndicator(),
            if (groups.isEmpty)
              FilledButton(
                onPressed: busy ? null : () => run(),
                child: const Text('Simuler la journée'),
              )
            else ...[
              for (final g in groups)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(g['name']),
                  subtitle: Text(
                    "${g['speed']} km/h · ${g['autonomy']} km\nDépart ${_date(widget.start + (g['offset'] as int) * 60000, short: true)}",
                  ),
                  onTap: busy ? null : () => edit(g),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Adapter les horaires',
                        onPressed: busy ? null : () => edit(g),
                        icon: const Icon(Icons.tune_rounded),
                      ),
                      if (groups.length > 1)
                        IconButton(
                          tooltip: 'Retirer de la simulation',
                          onPressed: busy
                              ? null
                              : () => run([...groups]..remove(g)),
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                ),
              if (groups.length < 40)
                OutlinedButton(
                  onPressed: busy ? null : () => edit(),
                  child: const Text('Ajouter un groupe'),
                ),
              TextButton(
                onPressed: busy ? null : () => run(),
                child: const Text('Reprendre les groupes inscrits'),
              ),
            ],
          ],
        ),
        if (groups.isNotEmpty && legs.isEmpty)
          const Text('Aucune étape à simuler.'),
        for (final l in legs)
          ClubCard(
            "${l['group']['name']} · ${widget.steps.where((s) => s['id'] == l['step']).firstOrNull?['name'] ?? 'Étape'}",
            icon: l['warning'] == null
                ? Icons.flag_outlined
                : Icons.warning_amber_rounded,
            children: [
              Text(
                "${_date(l['start'], short: true)} → ${_date(l['end'], short: true)}",
              ),
              Text("Pause · ${_min(l['pause'])}"),
              if (l['warning'] != null)
                Text(
                  l['warning'],
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              TextButton(
                onPressed: busy ? null : () => edit(l['group']),
                child: const Text('Adapter les horaires'),
              ),
            ],
          ),
      ],
    );
  }
}
