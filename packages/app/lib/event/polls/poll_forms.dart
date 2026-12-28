import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:hollybike/event/types/euros.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/inputs/glass_picker_field.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'ride_poll.dart';

class PollEditor extends StatefulWidget {
  final Future<RidePoll> Function(PollData) create;
  final String title, note;
  final PollDate? initialSlot;
  const PollEditor({
    super.key,
    required this.create,
    this.title = '',
    this.note = '',
    this.initialSlot,
  });
  @override
  State<PollEditor> createState() => _PollEditorState();
}

class _PollEditorState extends State<PollEditor> {
  late final initial = widget.initialSlot?.start.isAfter(DateTime.now()) == true
      ? widget.initialSlot
      : null;
  late final dates = <PollDate>[?initial];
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

  Future<void> _leave() async {
    if (busy || ModalRoute.isCurrentOf(context) != true) return;
    if ((initial == null
            ? dates.isNotEmpty
            : dates.length != 1 || dates.first != initial) ||
        rides.isNotEmpty ||
        title.text != widget.title ||
        note.text != widget.note) {
      FocusScope.of(context).unfocus();
      final discard = await showGlassConfirmationDialog(
        context: context,
        title: 'Quitter le sondage ?',
        message: 'Les modifications apportées au sondage seront perdues.',
        confirmLabel: 'Abandonner',
        destructiveConfirm: true,
      );
      if (!mounted ||
          discard != true ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
    }
    Navigator.pop(context);
  }

  void _clearError(String _) {
    if (error != null) setState(() => error = null);
  }

  String _times(PollDate date) {
    final time = DateFormat('HH:mm', 'fr_FR');
    final end = DateUtils.isSameDay(date.start, date.finish)
        ? time
        : DateFormat('d MMM y · HH:mm', 'fr_FR');
    return '${time.format(date.start)} – ${end.format(date.finish)}';
  }

  Future<void> _add<T>(List<T> list, Widget editor, [int? index]) async {
    FocusScope.of(context).unfocus();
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
    FocusScope.of(context).unfocus();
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: EventWorkspace(
        title: 'Nouveau sondage',
        body: AbsorbPointer(
          absorbing: busy,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              RideSpacing.inset,
              RideSpacing.gap,
              RideSpacing.inset,
              RideSpacing.section,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const EventSectionTitle('La sortie'),
                const SizedBox(height: RideSpacing.gap),
                EventPanel(
                  child: Column(
                    spacing: RideSpacing.gap,
                    children: [
                      TextField(
                        maxLength: 100,
                        controller: title,
                        onChanged: _clearError,
                        buildCounter: _counter,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: buildGlassInputDecoration(
                          context,
                          labelText: 'Nom de la sortie',
                        ).copyWith(hintText: 'Tour des Bauges'),
                      ),
                      TextField(
                        maxLength: 600,
                        // The source outing accepts a longer description.
                        // Editing it here must not truncate its last lines.
                        maxLengthEnforcement: widget.note.length > 600
                            ? MaxLengthEnforcement.none
                            : null,
                        minLines: 2,
                        maxLines: 4,
                        controller: note,
                        onChanged: (value) {
                          if (widget.note.length > 600) {
                            setState(() => error = null);
                          } else {
                            _clearError(value);
                          }
                        },
                        buildCounter: _counter,
                        textCapitalization: TextCapitalization.sentences,
                        decoration:
                            buildGlassInputDecoration(
                              context,
                              labelText: 'Précisions',
                            ).copyWith(
                              alignLabelWithHint: true,
                              hintText: 'Rendez-vous, équipement… (facultatif)',
                              errorText: note.text.length > 600
                                  ? 'Raccourcissez les précisions à 600 caractères.'
                                  : null,
                              errorMaxLines: 2,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: RideSpacing.section),
                if (widget.initialSlot != null &&
                    initial == null &&
                    dates.isEmpty)
                  Text(
                    'Le départ saisi est déjà passé. Choisissez une date à venir.',
                    style: TextStyle(color: scheme.tertiary),
                  ),
                _Proposals(
                  title: 'Dates proposées',
                  icon: Icons.calendar_month_outlined,
                  action: 'Ajouter une date',
                  add: () =>
                      _add(dates, _DateEditor(previous: dates.lastOrNull)),
                  items: [
                    for (final (i, date) in dates.indexed)
                      _Proposal(
                        title: DateFormat(
                          'EEEE d MMMM y',
                          'fr_FR',
                        ).format(date.start),
                        detail: _times(date),
                        edit: () => _add(dates, _DateEditor(initial: date), i),
                        remove: () => setState(() {
                          dates.removeAt(i);
                          error = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: RideSpacing.section),
                _Proposals(
                  title: 'Destinations',
                  icon: Icons.place_outlined,
                  action: 'Ajouter une destination',
                  add: () => _add(rides, const _OptionEditor()),
                  items: [
                    for (final (i, ride) in rides.indexed)
                      _Proposal(
                        title: ride.destination,
                        detail: ride.caption,
                        edit: () =>
                            _add(rides, _OptionEditor(initial: ride), i),
                        remove: () => setState(() {
                          rides.removeAt(i);
                          error = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: RideSpacing.inset),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: RideSpacing.small,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: scheme.onPrimaryContainer,
                      size: 18,
                    ),
                    Expanded(
                      child: Text(
                        'Les membres du club votent pour les dates de chaque destination. '
                        'Après le lancement, les propositions sont définitives.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.45,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        bottomBar: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: RideSpacing.small,
          children: [
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(error!, style: TextStyle(color: scheme.error)),
              ),
            FilledButton.icon(
              onPressed: busy ? null : _send,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.how_to_vote_outlined, size: 20),
              label: Text(
                busy ? 'Envoi en cours…' : 'Lancer le sondage',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget? _counter(
  BuildContext context, {
  required int currentLength,
  required int? maxLength,
  required bool isFocused,
}) => maxLength != null && currentLength >= maxLength - 15
    ? Text('$currentLength / $maxLength')
    : null;

class _Proposals extends StatelessWidget {
  final String title, action;
  final IconData icon;
  final VoidCallback add;
  final List<_Proposal> items;

  const _Proposals({
    required this.title,
    required this.action,
    required this.icon,
    required this.add,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Column(
      spacing: RideSpacing.gap,
      children: [
        EventSectionTitle(
          title,
          trailing: Text(
            '${items.length} / 6',
            style: theme.textTheme.labelLarge?.copyWith(
              color: c.onPrimaryContainer,
            ),
          ),
        ),
        ContentReveal(
          resize: true,
          child: EventPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final item in items) ...[
                  item,
                  if (item != items.last || items.length < 6)
                    Divider(
                      height: 1,
                      indent: RideSpacing.inset,
                      endIndent: RideSpacing.inset,
                      color: c.onPrimary.withValues(alpha: .10),
                    ),
                ],
                if (items.length < 6)
                  InkWell(
                    onTap: add,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: RideSpacing.inset,
                        vertical: RideSpacing.gap,
                      ),
                      child: Row(
                        spacing: RideSpacing.gap,
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: c.secondary.withValues(alpha: .12),
                            foregroundColor: c.secondary,
                            child: Icon(icon, size: 20),
                          ),
                          Expanded(
                            child: Text(
                              action,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: c.secondary,
                              ),
                            ),
                          ),
                          Icon(Icons.add_rounded, color: c.secondary, size: 22),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Proposal extends StatelessWidget {
  final String title, detail;
  final VoidCallback edit, remove;

  const _Proposal({
    required this.title,
    required this.detail,
    required this.edit,
    required this.remove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onPrimaryContainer;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: edit,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 0, 12),
              child: Row(
                spacing: RideSpacing.small,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(title, style: theme.textTheme.titleSmall),
                        Text(
                          detail,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.edit_outlined,
                    semanticLabel: 'Modifier',
                    color: muted,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Retirer',
          onPressed: remove,
          color: muted,
          icon: const Icon(Icons.close_rounded, size: 20),
        ),
      ],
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
        const EventSectionTitle('Départ'),
        _when(start, true),
        const Padding(
          padding: EdgeInsets.only(top: RideSpacing.gap),
          child: EventSectionTitle('Retour'),
        ),
        _when(finish, false),
        if (!ok)
          Text(
            start.isAfter(DateTime.now())
                ? 'Choisissez un retour après le départ.'
                : 'Choisissez un départ à venir.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: ok
              ? () => Navigator.pop(context, PollDate(start, finish))
              : null,
          child: const Text('Valider la date', textAlign: TextAlign.center),
        ),
      ],
    );
  }

  Widget _when(DateTime value, bool first) {
    final day = GlassPickerField(
      text: DateFormat('d MMM y', 'fr_FR').format(value),
      labelText: 'Date',
      icon: Icons.calendar_today_outlined,
      onTap: () => _pick(first, true),
    );
    final time = GlassPickerField(
      text: DateFormat('HH:mm', 'fr_FR').format(value),
      labelText: 'Heure',
      icon: Icons.access_time_rounded,
      onTap: () => _pick(first, false),
    );
    return LayoutBuilder(
      builder: (_, size) {
        if (size.maxWidth < MediaQuery.textScalerOf(context).scale(330)) {
          return Column(spacing: RideSpacing.gap, children: [day, time]);
        }
        return Row(
          spacing: RideSpacing.gap,
          children: [
            Expanded(flex: 3, child: day),
            Expanded(flex: 2, child: time),
          ],
        );
      },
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
  late String cost = editableEuros(widget.initial?.cost);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), cents = euroCents(cost);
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
          buildCounter: _counter,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (v) => setState(() => destination = v),
          decoration: buildGlassInputDecoration(
            context,
            labelText: 'Destination',
          ).copyWith(hintText: 'Col du Granier'),
        ),
        TextFormField(
          initialValue: cost,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          onChanged: (v) => setState(() => cost = v),
          decoration:
              buildGlassInputDecoration(
                context,
                labelText: 'Prix par pers.',
              ).copyWith(
                suffixText: '€',
                hintText: '0,00',
                helperText: 'Indiquez 0 si la sortie est gratuite.',
                helperMaxLines: 3,
                errorMaxLines: 4,
                errorText: valid || cost.isEmpty
                    ? null
                    : 'De 0 à 100 000 €, avec deux décimales au maximum.',
              ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: RideSpacing.small),
          child: EventSectionTitle('Difficulté'),
        ),
        Column(
          children: [
            for (final e in levels.entries)
              RideSheetOption(
                title: e.value,
                icon: switch (e.key) {
                  'easy' => Icons.signal_cellular_alt_1_bar_rounded,
                  'moderate' => Icons.signal_cellular_alt_2_bar_rounded,
                  _ => Icons.signal_cellular_alt_rounded,
                },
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
        FilledButton(
          onPressed: valid && destination.trim().isNotEmpty
              ? () => Navigator.pop(
                  context,
                  PollOption(destination.trim(), level, cents),
                )
              : null,
          child: const Text(
            'Valider la destination',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
