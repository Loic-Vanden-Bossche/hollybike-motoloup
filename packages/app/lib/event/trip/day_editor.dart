import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/types/euros.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/inputs/glass_picker_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:material_ui/material_ui.dart';

import '../types/event_details.dart';
import 'agenda.dart';
import 'trip.dart';

List<String> shiftedBookings(JsonMap board, String date, TripDay day) {
  final original = rows(board, 'days').firstWhere((d) => d['date'] == date);
  final delta = day.start.millisecondsSinceEpoch - (original['start'] as int);
  return [
    for (final s in rows(
      board,
      'services',
    ).where((s) => s['day'] == original['id']))
      "${s['name']} · ${clubDate(s['start'] + delta)} · ${s['confirmed']} confirmé(s)",
    for (final item in day.bookings)
      "${item.name} · ${item.at == null ? tripLabel(day.date) : clubDate(item.at!.millisecondsSinceEpoch)}",
  ];
}

class DayEditor extends StatefulWidget {
  final EventDetails details;
  final TripPlan plan;
  final String date;
  final Future<TripPlan> Function(TripDay?) save;
  final Future<List<String>> Function(TripDay day)? previewChange;
  const DayEditor({
    this.previewChange,
    super.key,
    required this.details,
    required this.plan,
    required this.date,
    required this.save,
  });
  @override
  State<DayEditor> createState() => _DayEditorState();
}

DateTime _on(DateTime date, TimeOfDay t) =>
    DateTime(date.year, date.month, date.day, t.hour, t.minute);

class _DayEditorState extends State<DayEditor> {
  late final original = widget.plan.on(widget.date);
  late final event = widget.details.event;
  late DateTime date = DateTime.parse(widget.date);
  late final name = TextEditingController(text: original?.title);
  late final budget = TextEditingController(
    text: editableEuros(original?.budget),
  );
  late final steps = <int>{...?original?.steps};
  late final bookings = [...?original?.bookings];
  late final rooms = [...?original?.rooms];
  late TimeOfDay start = _initial(true), finish = _initial(false);
  bool saving = false;
  String? error;
  final _feedback = GlobalKey();
  GlobalKey? _invalid;
  final _nameField = GlobalKey(), _budgetField = GlobalKey();

  void _report(String issue, [GlobalKey? field]) {
    setState(() {
      saving = false;
      error = issue;
      _invalid = field;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || error != issue) return;
      final target = (field ?? _feedback).currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: .35);
    });
  }

  void _clearError(String _) {
    if (error != null) setState(() => error = null);
  }

  // Compare the editable values, including bookings and room allocations.
  // Build them before the first edit so a new day with defaults starts clean.
  late final String _initialValues;
  String _values() => jsonEncode([
    tripDate(date),
    name.text,
    budget.text,
    start.hour,
    start.minute,
    finish.hour,
    finish.minute,
    steps.toList()..sort(),
    bookings,
    rooms,
  ]);

  @override
  void initState() {
    super.initState();
    _initialValues = _values();
  }

  TimeOfDay _initial(bool first) {
    if (original != null) {
      return TimeOfDay.fromDateTime(first ? original!.start : original!.finish);
    }
    final from = event.startDate.toLocal(), to = event.endDate!.toLocal();
    final t = _on(date, TimeOfDay(hour: first ? 9 : 18, minute: 0));
    if (t.isBefore(from)) {
      return TimeOfDay.fromDateTime(from.add(const Duration(seconds: 59)));
    }
    if (t.isAfter(to)) return TimeOfDay.fromDateTime(to);
    return TimeOfDay.fromDateTime(t);
  }

  @override
  void dispose() {
    name.dispose();
    budget.dispose();
    super.dispose();
  }

  Future<void> _save({bool delete = false}) async {
    if (saving) return;
    FocusScope.of(context).unfocus();
    final value = euroCents(budget.text);
    final day = TripDay(
      date: tripDate(date),
      title: name.text.trim(),
      start: _on(date, start),
      finish: _on(date, finish),
      budget: value,
      steps: steps.toList(),
      bookings: bookings,
      rooms: rooms,
    );
    if (delete) {
      final yes = await confirmClub(
        context,
        'Supprimer la journée ?',
        'Vous supprimerez définitivement les documents privés et partagés de cette journée. Les liens envoyés aux proches seront révoqués.\n\n'
            'Le programme, les chambres, les réservations, le matériel et le budget de la journée seront retirés. Les itinéraires et les dépenses de la sortie seront conservés.',
        'Supprimer',
        destructive: true,
      );
      if (!mounted || !yes) return;
    } else {
      final issue = budget.text.isNotEmpty && value == null
          ? 'Vérifiez le montant du budget.'
          : day.validate(event, widget.plan, original?.date);
      if (issue != null) {
        _report(
          issue,
          budget.text.isNotEmpty && value == null
              ? _budgetField
              : day.title.isEmpty
              ? _nameField
              : null,
        );
        return;
      }
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (!delete &&
          original != null &&
          widget.previewChange != null &&
          (day.start != original!.start || day.finish != original!.finish)) {
        final changes = await widget.previewChange!(day);
        if (!mounted) return;
        if (!await confirmClub(
          context,
          'Décaler cette journée ?',
          [
            '${tripLabel(original!.date)} → ${tripLabel(day.date)} · ${day.hours}',
            ...changes,
            'Heures du téléphone. Les réservations suivent cette journée. Vérifiez les repas et les nuits auprès des prestataires.',
          ].join('\n'),
          'Confirmer le décalage',
        )) {
          if (mounted) setState(() => saving = false);
          return;
        }
        if (!mounted) return;
      }
      final saved = await widget.save(delete ? null : day);
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      _report(switch (e is DioException ? e.response?.statusCode : null) {
        409 => 'Le programme a changé. Revenez au voyage et actualisez-le avant de modifier cette journée.',
        403 => 'Cette sortie n’est plus modifiable.',
        400 => 'Vérifiez les dates, les étapes et les inscriptions du groupe.',
        _ => 'Enregistrement impossible. Vérifiez la connexion et réessayez.',
      });
    }
  }

  Future<void> _date() async {
    final day = await showDatePicker(
      context: context,
      initialDate: date.isBefore(event.startDate.toLocal())
          ? event.startDate.toLocal()
          : date.isAfter(event.endDate!.toLocal())
          ? event.endDate!.toLocal()
          : date,
      firstDate: event.startDate.toLocal(),
      lastDate: event.endDate!.toLocal(),
    );
    if (day == null || !mounted) return;
    setState(() {
      date = day;
      error = null;
      for (final (i, b) in bookings.indexed) {
        if (b.at != null) {
          bookings[i] = Booking(
            b.kind,
            b.name,
            at: _on(day, TimeOfDay.fromDateTime(b.at!)),
            note: b.note,
            confirmed: b.confirmed,
          );
        }
      }
    });
  }

  Widget _clock(bool first) {
    final time = first ? start : finish;
    return GlassPickerField(
      labelText: first ? 'Début' : 'Fin',
      icon: Icons.schedule_rounded,
      text: tripClock(_on(date, time)),
      onTap: () async {
        FocusScope.of(context).unfocus();
        final t = await showTimePicker(context: context, initialTime: time);
        if (t != null && mounted) {
          setState(() {
            error = null;
            if (first) {
              start = t;
            } else {
              finish = t;
            }
          });
        }
      },
    );
  }

  Future<void> _booking([Booking? current]) async {
    FocusScope.of(context).unfocus();
    final updated = await showRideSheet<Booking>(
      context: context,
      builder: (_) => _BookingForm(
        date: date,
        current: current,
        allowStay: bookings.every((b) => b == current || b.kind != 'stay'),
        requireStay: current?.kind == 'stay' && rooms.isNotEmpty,
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        error = null;
        if (current == null) {
          bookings.add(updated);
        } else {
          bookings[bookings.indexOf(current)] = updated;
        }
      });
    }
  }

  Future<void> _room([Room? current]) async {
    final reserved = rooms
        .where((r) => r != current)
        .expand((r) => r.guests)
        .toSet();
    final selected = <String>{...?current?.guests};
    final otherNames = {
      for (final room in rooms)
        if (room != current) room.name.trim().toLowerCase(),
    };
    var number = rooms.length + 1;
    while (otherNames.contains('chambre $number')) {
      number++;
    }
    var label = current?.name ?? 'Chambre $number';
    bool duplicate() => otherNames.contains(label.trim().toLowerCase());
    FocusScope.of(context).unfocus();
    final updated = await showRideSheet<Room>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, redraw) => RideSheetForm(
          title: 'Répartir la chambre',
          icon: Icons.bed_outlined,
          subtitle: switch (selected.length) {
            0 => 'Sélectionnez les occupants.',
            1 => '1 personne sélectionnée',
            final count => '$count personnes sélectionnées',
          },
          footer: FilledButton(
            onPressed: label.trim().isEmpty || duplicate() || selected.isEmpty
                ? null
                : () =>
                      Navigator.pop(ctx, Room(label.trim(), selected.toList())),
            child: const Text('Attribuer'),
          ),
          children: [
            TextFormField(
              initialValue: label,
              decoration:
                  buildGlassInputDecoration(
                    ctx,
                    labelText: 'Nom ou numéro',
                  ).copyWith(
                    errorText: duplicate()
                        ? 'Ce nom de chambre est déjà utilisé.'
                        : null,
                  ),
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 2,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.singleLineFormatter,
              ],
              maxLength: 60,
              onChanged: (s) => redraw(() => label = s),
            ),
            Column(
              children: [
                for (final member in widget.plan.members.entries)
                  RideSheetOption(
                    title: member.value,
                    selected: selected.contains(member.key),
                    subtitle: reserved.contains(member.key)
                        ? 'Déjà attribué'
                        : null,
                    trailing: reserved.contains(member.key)
                        ? const Icon(Icons.lock_outline_rounded, size: 20)
                        : selected.contains(member.key)
                        ? null
                        : const Icon(Icons.circle_outlined, size: 20),
                    onTap: reserved.contains(member.key)
                        ? null
                        : () => redraw(() {
                            if (!selected.remove(member.key)) {
                              selected.add(member.key);
                            }
                          }),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        error = null;
        if (current == null) {
          rooms.add(updated);
        } else {
          rooms[rooms.indexOf(current)] = updated;
        }
      });
    }
  }

  Widget _schedule() => EventPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        GlassPickerField(
          labelText: 'Date',
          text: tripLabel(tripDate(date)),
          icon: Icons.calendar_today_outlined,
          onTap: _date,
        ),
        TextField(
          key: _nameField,
          controller: name,
          maxLength: 100,
          minLines: 1,
          maxLines: 3,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          onChanged: _clearError,
          decoration: InputDecoration(
            labelText: 'Nom de la journée',
            hintText: 'Chambéry – Briançon',
            errorText: _invalid == _nameField ? error : null,
          ),
        ),
        LayoutBuilder(
          builder: (context, box) =>
              box.maxWidth < MediaQuery.textScalerOf(context).scale(270)
              ? Column(spacing: 14, children: [_clock(true), _clock(false)])
              : Row(
                  spacing: 12,
                  children: [
                    Expanded(child: _clock(true)),
                    Expanded(child: _clock(false)),
                  ],
                ),
        ),
        TextField(
          key: _budgetField,
          controller: budget,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: _clearError,
          decoration: InputDecoration(
            labelText: 'Budget du groupe (€)',
            errorText: _invalid == _budgetField ? error : null,
          ),
        ),
      ],
    ),
  );

  Widget _itinerary() {
    final theme = Theme.of(context), c = theme.colorScheme;
    final sorted = [...widget.details.journeySteps]
      ..sort((a, b) => a.position.compareTo(b.position));
    final selected = sorted.where((s) => steps.contains(s.id)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        EventSectionTitle(
          'Itinéraire',
          trailing: sorted.isEmpty
              ? null
              : Semantics(
                  liveRegion: true,
                  label: '$selected sur ${sorted.length}',
                  excludeSemantics: true,
                  child: Text(
                    '$selected / ${sorted.length}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: c.secondary,
                    ),
                  ),
                ),
        ),
        Text(
          sorted.isEmpty
              ? 'Ajoutez des étapes dans la fiche de la sortie, puis associez-les ici.'
              : 'Cochez les étapes du jour. Pour une journée de repos, laissez la sélection vide.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: c.onPrimaryContainer,
          ),
        ),
        if (sorted.isNotEmpty)
          EventPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final s in sorted)
                  Builder(
                    builder: (_) {
                      final other = widget.plan.forStep(s.id);
                      final locked = other != null && other.date != widget.date;
                      final checked = steps.contains(s.id);
                      final label = s.name ?? 'Étape ${s.position + 1}';
                      if (locked) {
                        return ListTile(
                          leading: Icon(
                            Icons.lock_outline_rounded,
                            color: c.onPrimaryContainer,
                            size: 20,
                          ),
                          minLeadingWidth: 24,
                          title: Text(label, style: theme.textTheme.titleSmall),
                          subtitle: Text(
                            'Affectée au ${tripLabel(other.date)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: c.onPrimaryContainer,
                            ),
                          ),
                        );
                      }
                      return CheckboxListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          label,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: checked ? c.secondary : c.onPrimary,
                          ),
                        ),
                        subtitle: Text(
                          s.journey.distanceLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.onPrimaryContainer,
                          ),
                        ),
                        selected: checked,
                        selectedTileColor: c.secondary.withValues(alpha: .10),
                        activeColor: c.secondary,
                        checkColor: c.onSecondary,
                        value: checked,
                        onChanged: (v) => setState(() {
                          error = null;
                          if (v == true) {
                            steps.add(s.id);
                          } else {
                            steps.remove(s.id);
                          }
                        }),
                      );
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _reservation(Booking b) {
    final locked = b.kind == 'stay' && rooms.isNotEmpty;
    return RideAction(
      icon: bookingIcons[b.kind] ?? Icons.event_outlined,
      label: b.name,
      detail: Text(
        [
          if (b.at != null) tripClock(b.at!),
          b.confirmed ? 'Réservé' : 'À confirmer',
          if (locked) 'Hébergement lié aux chambres',
        ].join(' · '),
      ),
      onTap: () => _booking(b),
      trailing: locked
          ? const Tooltip(
              message: 'Retirez les chambres avant de retirer l’hébergement.',
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Icon(Icons.lock_outline_rounded, size: 20),
              ),
            )
          : IconButton(
              tooltip: 'Retirer la réservation',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => setState(() {
                error = null;
                bookings.remove(b);
              }),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final stay = bookings.any((b) => b.kind == 'stay');
    final remaining =
        widget.plan.members.length - rooms.expand((r) => r.guests).length;
    final pinned =
        MediaQuery.viewInsetsOf(context).bottom == 0 &&
        MediaQuery.sizeOf(context).height >= 510;
    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (error != null && _invalid == null)
          Semantics(
            key: _feedback,
            liveRegion: true,
            child: Text(
              error!,
              style: theme.textTheme.bodySmall?.copyWith(color: c.error),
            ),
          ),
        FilledButton.icon(
          onPressed: saving ? null : () => _save(),
          icon: const Icon(Icons.check),
          label: Text(
            saving ? 'Enregistrement…' : 'Enregistrer la journée',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
    return UnsavedChanges(
      isDirty: () => _initialValues != _values(),
      busy: saving,
      onSave: _save,
      child: EventWorkspace(
        title: original == null ? 'Préparer la journée' : 'Modifier la journée',
        bottomBar: pinned ? footer : null,
        body: IgnorePointer(
          ignoring: saving,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                _schedule(),
                const SizedBox(height: 2),
                _itinerary(),
                const SizedBox(height: 2),
                const EventSectionTitle('Repas, nuit et réservations'),
                Text(
                  'Les informations saisies sont visibles par les inscrits. La réservation se fait auprès du prestataire.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: c.onPrimaryContainer,
                  ),
                ),
                if (bookings.isNotEmpty)
                  RideActions(children: bookings.map(_reservation).toList()),
                if (bookings.length < 32)
                  OutlinedButton.icon(
                    onPressed: () => _booking(),
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter une réservation'),
                  ),
                if (stay) ...[
                  const SizedBox(height: 2),
                  const EventSectionTitle('Chambres'),
                  Text(
                    remaining == 0
                        ? 'Tout le groupe est logé.'
                        : 'Places à attribuer · $remaining',
                  ),
                  if (rooms.isNotEmpty)
                    RideActions(
                      children: [
                        for (final r in rooms)
                          RideAction(
                            icon: Icons.bed_outlined,
                            label: r.name,
                            detail: Text(
                              r.guests
                                  .map((key) => widget.plan.members[key])
                                  .join(', '),
                            ),
                            onTap: () => _room(r),
                            trailing: IconButton(
                              tooltip: 'Retirer la chambre',
                              onPressed: () => setState(() {
                                error = null;
                                rooms.remove(r);
                              }),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                          ),
                      ],
                    ),
                  if (remaining > 0)
                    OutlinedButton.icon(
                      onPressed: () => _room(),
                      icon: const Icon(Icons.bed_outlined),
                      label: const Text('Ajouter une chambre'),
                    ),
                ],
                if (original != null)
                  TextButton.icon(
                    onPressed: () => _save(delete: true),
                    style: TextButton.styleFrom(foregroundColor: c.error),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Supprimer la journée'),
                  ),
                if (!pinned) footer,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BookingForm extends StatefulWidget {
  final Booking? current;
  final DateTime date;
  final bool allowStay, requireStay;
  const _BookingForm({
    required this.current,
    required this.date,
    required this.allowStay,
    required this.requireStay,
  });
  @override
  State<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends State<_BookingForm> {
  late String kind = widget.current?.kind ?? 'food',
      name = widget.current?.name ?? '',
      note = widget.current?.note ?? '';
  late bool confirmed = widget.current?.confirmed ?? false;
  late DateTime? at = widget.current?.at;
  @override
  Widget build(BuildContext context) => RideSheetForm(
    title: 'Réservation',
    icon: bookingIcons[kind] ?? Icons.event_outlined,
    subtitle: widget.requireStay ? 'Hébergement lié aux chambres.' : null,
    footer: FilledButton(
      onPressed: name.trim().isEmpty
          ? null
          : () => Navigator.pop(
              context,
              Booking(
                kind,
                name.trim(),
                note: note.trim(),
                at: at,
                confirmed: confirmed,
              ),
            ),
      child: const Text('Valider'),
    ),
    children: [
      if (!widget.requireStay)
        Wrap(
          spacing: 8,
          children: [
            for (final e in bookingKinds.entries)
              if (e.key != 'stay' || widget.allowStay)
                ChoiceChip(
                  label: Text(e.value),
                  selected: kind == e.key,
                  onSelected: (_) => setState(() => kind = e.key),
                ),
          ],
        ),
      TextFormField(
        initialValue: name,
        minLines: 1,
        maxLines: 2,
        textInputAction: TextInputAction.done,
        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
        maxLength: 100,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (s) => setState(() => name = s),
        decoration: buildGlassInputDecoration(
          context,
          labelText: kind == 'other' ? 'Nom ou activité' : 'Établissement',
        ),
      ),
      Row(
        children: [
          Expanded(
            child: GlassPickerField(
              labelText: 'Heure',
              icon: Icons.schedule_rounded,
              text: at == null ? 'Ajouter une heure' : tripClock(at!),
              onTap: () async {
                FocusScope.of(context).unfocus();
                final time = await showTimePicker(
                  context: context,
                  initialTime: at == null
                      ? const TimeOfDay(hour: 12, minute: 30)
                      : TimeOfDay.fromDateTime(at!),
                );
                if (time != null && mounted) {
                  setState(() => at = _on(widget.date, time));
                }
              },
            ),
          ),
          if (at != null)
            IconButton(
              tooltip: 'Retirer l’heure',
              onPressed: () => setState(() => at = null),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      TextFormField(
        initialValue: note,
        minLines: 2,
        maxLines: 3,
        maxLength: 500,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (s) => note = s,
        decoration: buildGlassInputDecoration(
          context,
          labelText: 'Adresse et détails',
        ),
      ),
      RideSwitch(
        contentPadding: EdgeInsets.zero,
        title: const Text('Réservation confirmée'),
        value: confirmed,
        onChanged: (v) => setState(() => confirmed = v),
      ),
    ],
  );
}
