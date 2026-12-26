import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'ride_poll.dart';

class PollEditor extends StatefulWidget {
  final Future<RidePoll> Function(PollData) create;
  final String title, note;
  const PollEditor({
    super.key,
    required this.create,
    this.title = '',
    this.note = '',
  });
  @override
  State<PollEditor> createState() => _PollEditorState();
}

class _PollEditorState extends State<PollEditor> {
  final dates = <PollDate>[];
  final rides = <PollOption>[];
  late final title = TextEditingController(text: widget.title);
  late final note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    super.dispose();
  }

  bool busy = false;
  String? error;

  Future<void> _add<T>(List<T> list, Widget editor, [int? index]) async {
    final value = await showRideSheet<T>(
      context: context,
      builder: (_) => SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: editor,
      ),
    );
    if (!mounted || value == null) return;
    setState(() {
      error = null;
      if (index == null) {
        list.add(value);
      } else {
        list[index] = value;
      }
    });
  }

  Future<void> _send() async {
    if (busy) return;
    String? issue;
    if (title.text.trim().isEmpty) {
      issue = 'Donnez un nom à la sortie.';
    } else if (title.text.length > 100 || note.text.length > 600) {
      issue = 'Limitez le nom à 100 caractères et les précisions à 600.';
    } else if (dates.isEmpty || rides.isEmpty) {
      issue = 'Ajoutez au moins une date et une destination.';
    } else if (dates.any((d) => !d.start.isAfter(DateTime.now()))) {
      issue = 'Choisissez un départ à venir.';
    } else if (dates.map((d) => (d.start, d.finish)).toSet().length !=
            dates.length ||
        rides
                .map((r) => (r.destination.toLowerCase(), r.level, r.cost))
                .toSet()
                .length !=
            rides.length) {
      issue = 'Retirez les doublons avant de lancer le sondage.';
    }
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final sorted = [...dates]..sort((a, b) => a.start.compareTo(b.start));
      final result = await widget.create({
        'title': title.text.trim(),
        'note': note.text.trim(),
        'slots': [for (final d in sorted) d.data],
        'rides': [for (final r in rides) r.data],
      });
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context, result);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = pollError(e);
        });
      }
    }
  }

  Widget _item(
    String label,
    String? detail,
    VoidCallback edit,
    VoidCallback remove,
  ) {
    return Material(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: edit,
        title: Text(label),
        subtitle: detail == null ? null : Text(detail),
        trailing: IconButton(
          tooltip: 'Retirer',
          onPressed: remove,
          icon: const Icon(Icons.close_rounded),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const FittedBox(child: Text('Nouveau sondage'))),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              TextField(
                maxLength: 100,
                controller: title,
                textCapitalization: TextCapitalization.sentences,
                decoration: buildGlassInputDecoration(
                  context,
                  labelText: 'Nom de la sortie',
                ),
              ),
              TextField(
                maxLength: 600,
                minLines: 1,
                maxLines: 4,
                controller: note,
                decoration: buildGlassInputDecoration(
                  context,
                  labelText: 'Précisions',
                ),
              ),
              Text('Dates proposées', style: theme.textTheme.titleMedium),
              for (final (i, date) in dates.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _item(
                    date.label,
                    null,
                    () => _add(dates, _DateEditor(initial: date), i),
                    () => setState(() => dates.removeAt(i)),
                  ),
                ),
              if (dates.length < 6)
                TextButton.icon(
                  onPressed: () =>
                      _add(dates, _DateEditor(previous: dates.lastOrNull)),
                  icon: const Icon(Icons.event_available_outlined),
                  label: const Text('Ajouter une date'),
                ),
              const SizedBox(height: 12),
              Text('Destinations', style: theme.textTheme.titleMedium),
              for (final (i, ride) in rides.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _item(
                    ride.destination,
                    ride.caption,
                    () => _add(rides, _OptionEditor(initial: ride), i),
                    () => setState(() => rides.removeAt(i)),
                  ),
                ),
              if (rides.length < 6)
                TextButton.icon(
                  onPressed: () => _add(rides, const _OptionEditor()),
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: const Text('Ajouter une destination'),
                ),
              const SizedBox(height: 16),
              const Text(
                'Chaque membre du club pourra choisir les dates qui lui conviennent pour chaque destination. Les propositions seront ensuite fixes.',
              ),
              const SizedBox(height: 16),
              if (error != null)
                Text(error!, style: TextStyle(color: theme.colorScheme.error)),
              if (busy)
                const LinearProgressIndicator()
              else
                FilledButton(
                  onPressed: _send,
                  child: const Text('Lancer le sondage'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateEditor extends StatefulWidget {
  final PollDate? initial, previous;
  const _DateEditor({this.initial, this.previous});
  @override
  State<_DateEditor> createState() => _DateEditorState();
}

class _DateEditorState extends State<_DateEditor> {
  late DateTime start, finish;

  @override
  void initState() {
    super.initState();
    final last = widget.previous;
    final today = DateTime.now();
    start =
        widget.initial?.start ??
        (last == null
            ? DateTime(today.year, today.month, today.day + 1, 9)
            : DateTime(
                last.start.year,
                last.start.month,
                last.start.day + 7,
                last.start.hour,
                last.start.minute,
              ));
    finish =
        widget.initial?.finish ??
        start.add(
          last == null
              ? const Duration(hours: 8)
              : last.finish.difference(last.start),
        );
  }

  Future<void> _pick(bool first, bool day) async {
    final old = first ? start : finish;
    DateTime next;
    if (day) {
      final now = DateTime.now();
      final picked = await showDatePicker(
        context: context,
        initialDate: old.isBefore(now) ? now : old,
        firstDate: now,
        lastDate: DateTime(2099, 12, 31),
      );
      if (picked == null || !mounted) return;
      next = DateTime(
        picked.year,
        picked.month,
        picked.day,
        old.hour,
        old.minute,
      );
    } else {
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(old),
      );
      if (picked == null || !mounted) return;
      next = DateTime(old.year, old.month, old.day, picked.hour, picked.minute);
    }
    setState(() {
      if (first) {
        if (day) {
          finish = DateTime(
            finish.year,
            finish.month,
            finish.day +
                DateTime.utc(next.year, next.month, next.day)
                    .difference(
                      DateTime.utc(start.year, start.month, start.day),
                    )
                    .inDays,
            finish.hour,
            finish.minute,
          );
        }
        start = next;
      } else {
        finish = next;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ok = start.isAfter(DateTime.now()) && finish.isAfter(start);
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RideSheetHeader(
          title: widget.initial == null ? 'Date proposée' : 'Modifier la date',
          icon: Icons.date_range_rounded,
        ),
        for (final (label, first, value) in [
          ('Départ', true, start),
          ('Retour', false, finish),
        ]) ...[
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _pick(first, true),
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(DateFormat('EEE d MMM y', 'fr_FR').format(value)),
              ),
              OutlinedButton(
                onPressed: () => _pick(first, false),
                child: Text(DateFormat('HH:mm', 'fr_FR').format(value)),
              ),
            ],
          ),
        ],
        if (!ok)
          const Text('Le départ doit être à venir et précéder le retour.'),
        FilledButton(
          onPressed: ok
              ? () => Navigator.pop(context, PollDate(start, finish))
              : null,
          child: const Text('Valider la date'),
        ),
      ],
    );
  }
}

class _OptionEditor extends StatefulWidget {
  final PollOption? initial;
  const _OptionEditor({this.initial});
  @override
  State<_OptionEditor> createState() => _OptionEditorState();
}

class _OptionEditorState extends State<_OptionEditor> {
  late String destination = widget.initial?.destination ?? '';
  late String level = widget.initial?.level ?? 'easy';
  late String cost = pollEuros(widget.initial?.cost);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), cents = pollCents(cost);
    final valid = cents != null && cents <= 10000000;
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RideSheetHeader(
          title: widget.initial == null
              ? 'Nouvelle destination'
              : 'Modifier la destination',
          icon: Icons.place_outlined,
        ),
        TextFormField(
          initialValue: destination,
          maxLength: 80,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (v) => setState(() => destination = v),
          decoration: buildGlassInputDecoration(
            context,
            labelText: 'Destination',
          ),
        ),
        Text('Difficulté', style: theme.textTheme.titleSmall),
        Column(
          children: [
            for (final e in levels.entries)
              RideSheetOption(
                title: e.value,
                selected: level == e.key,
                trailing: level == e.key
                    ? null
                    : Icon(
                        Icons.radio_button_unchecked_rounded,
                        size: 20,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                onTap: () => setState(() => level = e.key),
              ),
          ],
        ),
        TextFormField(
          initialValue: cost,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (v) => setState(() => cost = v),
          decoration: buildGlassInputDecoration(
            context,
            labelText: 'Prix / pers. (€)',
          ),
        ),
        if (!valid)
          Text(
            cost.isEmpty ? 'Indiquez 0 pour une sortie gratuite.' : 'Montant attendu entre 0 et 100 000 €, avec deux décimales au maximum.',
          ),
        FilledButton(
          onPressed: valid && destination.trim().isNotEmpty
              ? () => Navigator.pop(
                  context,
                  PollOption(destination.trim(), level, cents),
                )
              : null,
          child: const Text('Valider la destination'),
        ),
      ],
    );
  }
}
