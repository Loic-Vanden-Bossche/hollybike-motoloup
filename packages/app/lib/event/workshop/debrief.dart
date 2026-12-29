part of 'workshop_page.dart';

extension _Debrief on _WorkshopState {
  Widget debrief() {
    final JsonMap report = data['report'];
    final JsonMap? actual = steps.isEmpty
        ? null
        : _rows(report['steps'])
              .where((r) => r['step'] == step['id'])
              .firstOrNull;
    final int? budget = report['budget'];
    int? start = data['start'];
    for (final s in steps) {
      if (s == step) break;
      final duration = _total(s['current']);
      if (duration == null) {
        start = null;
        break;
      }
      start = start! + duration * 60000;
    }
    final duration = steps.isEmpty ? null : _total(current);
    final end = start == null || duration == null
        ? null
        : start + duration * 60000;
    final own = _lines(actual).isNotEmpty;
    Widget gap(String label, String before, String after, String diff) =>
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: Text('$before → $after'),
          trailing: Text(diff),
        );
    String timeGap(int? before, int? after) => before == null || after == null
        ? '—'
        : _diff(0, ((after - before) / 60000).round(), 'min');
    return ClubList(
      children: [
        ClubCard(
          'Bilan de la sortie',
          icon: Icons.insights_rounded,
          highlighted: true,
          children: [
            Text(
              "${report['covered']} étape(s) mesurée(s) sur ${report['total']}. Les mesures du groupe sont anonymisées.",
            ),
            Text("Dépenses · ${formatEventMoney(report['spent'])}"),
            if (budget != null)
              Text(
                "Budget · ${formatEventMoney(budget)} · Écart ${formatEventMoney(report['spent'] - budget)}",
              )
            else
              const Text('Budget non renseigné'),
            if (data['draft'] != null)
              FilledButton(
                onPressed: reading ? null : () => openDraft(data['draft']),
                child: const Text('Ouvrir le brouillon'),
              )
            else
              OutlinedButton(
                onPressed: () => nextEdition(report),
                child: const Text('Préparer la prochaine édition'),
              ),
          ],
        ),
        if (steps.isNotEmpty)
          ClubCard(
            "${step['name']} · V${step['version']}",
            children: [
              if (own) ...[
                _Preview(current, other: actual),
                const Text('Trait plein · prévu   /   Pointillés · mon tracé'),
              ],
              if (actual == null || actual['count'] == 0)
                const Text(
                  'Aucun relevé pour cette étape. Les écarts restent inconnus.',
                )
              else ...[
                Text("Prévu → réalisé · ${actual['count']} relevé(s)"),
                gap(
                  'Distance',
                  _km(current['meters']),
                  _km(actual['meters']),
                  _diff(current['meters'], actual['meters'], 'm'),
                ),
                gap(
                  'Roulage',
                  _min(current['minutes']),
                  _min(actual['minutes']),
                  _diff(current['minutes'], actual['minutes'], 'min'),
                ),
                gap(
                  'Pauses',
                  _min(_pauses(current)),
                  _min(actual['pause']),
                  _diff(_pauses(current), actual['pause'], 'min'),
                ),
                gap(
                  'Départ',
                  _date(start, short: true),
                  _date(actual['start'], short: true),
                  timeGap(start, actual['start']),
                ),
                gap(
                  'Arrivée',
                  _date(end, short: true),
                  _date(actual['end'], short: true),
                  timeGap(end, actual['end']),
                ),
              ],
              for (final stop in _rows(current['stops']))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.place_outlined),
                  title: Text(stop['name']),
                  subtitle: Text("Pause prévue · ${_min(stop['pause'])}"),
                  onTap: stop['point'] == null
                      ? null
                      : () => showLocation(_point(stop['point']), stop['name']),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> openDraft(int id) async {
    update(() => reading = true);
    try {
      final details = await context.read<EventRepository>().fetchEventDetails(
        id,
      );
      if (mounted) {
        await context.router.push(
          EventDetailsRoute(
            event: details.event.toMinimalEvent(),
            animate: false,
          ),
        );
      }
    } catch (_) {
      toast('Brouillon indisponible. Retrouvez-le dans les sorties.');
    } finally {
      if (mounted) update(() => reading = false);
    }
  }

  Future<void> nextEdition(JsonMap report) async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      firstDate: now,
      initialDate: now.add(const Duration(days: 7)),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (!mounted || day == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        DateTime.fromMillisecondsSinceEpoch(data['start']),
      ),
    );
    if (!mounted || time == null) return;
    final when = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (!when.isAfter(DateTime.now())) {
      toast('Choisissez un départ à venir.');
      return;
    }
    final measurements = _rows(report['steps']);
    final hasDuration =
        measurements.length == report['total'] &&
        measurements.every((r) => r['minutes'] != null) &&
        measurements.any((r) => r['minutes'] > 0);
    final hasPauses = measurements.any(
      (r) =>
          r['pause'] != null &&
          steps.any((s) => s['id'] == r['step'] && _pauses(s['current']) > 0),
    );
    final options = {
      'useBudget': false,
      'usePauses': false,
      'useDuration': false,
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('Prochaine édition'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Départ le ${_date(when.millisecondsSinceEpoch)}. Les étapes sont copiées sans les participants ni leurs relevés.',
                ),
                for (final (key, label) in const [
                  ('useBudget', 'Prendre les dépenses comme budget'),
                  ('usePauses', 'Ajuster les pauses'),
                  ('useDuration', 'Reprendre la durée mesurée'),
                ])
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(label),
                    value: options[key],
                    subtitle: key == 'useDuration' && !hasDuration
                        ? const Text(
                            'Il manque une durée mesurée sur au moins une étape.',
                          )
                        : null,
                    onChanged:
                        (key == 'useDuration' && !hasDuration) ||
                            (key == 'usePauses' && !hasPauses)
                        ? null
                        : (v) => refresh(() => options[key] = v!),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Créer le brouillon'),
            ),
          ],
        ),
      ),
    );
    if (mounted && ok == true) {
      await widget.submit({
        'action': 'next',
        'start': when.millisecondsSinceEpoch,
        ...options,
      });
    }
  }
}
