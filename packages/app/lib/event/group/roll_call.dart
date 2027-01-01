import 'dart:convert';

import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/event_workspace.dart';
import 'group_sheets.dart';
import 'outing_board.dart';
import 'ride_group.dart';
import 'signal_sheet.dart';

const _states = {
  'here': 'Présent',
  'pending': 'Attendu',
  'left': 'Parti de son côté',
  'meet': 'Au prochain arrêt',
};

String callSummary(RollCall call, List<RideMember> members, String? activity) {
  final expected = members.where((m) {
    final state = call.marks[m.id]?.state;
    return state != 'left' && state != 'meet';
  });
  final here = expected.where((m) => call.marks[m.id]?.state == 'here');
  int bikes(Iterable<RideMember> people) =>
      people.where((m) => m.pilot == null).length;
  final units = activity == null || activity == 'moto' ? 'motos' : 'vélos';
  return '${here.length}/${expected.length} personnes · ${bikes(here)}/${bikes(expected)} $units';
}

class RollCallView extends StatefulWidget {
  final OutingBoard data;
  final BoardSave save;
  final String? draftKey;

  const RollCallView({
    super.key,
    required this.data,
    required this.save,
    this.draftKey,
  });
  @override
  State<RollCallView> createState() => _RollCallViewState();
}

class _RollCallViewState extends State<RollCallView> {
  final _draft = <int, RollMark>{};
  bool _sending = false;
  String? _notice;
  RollCall? get current => widget.data.current;
  RideGroup get group => widget.data.group;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void didUpdateWidget(RollCallView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (current?.id != oldWidget.data.current?.id) {
      if (_draft.isNotEmpty) {
        _notice = 'Appel clôturé. Les réponses locales restantes n’ont pas été envoyées.';
      }
      _draft.clear();
      _persist();
    } else if (current case final stop?) {
      _prune(stop);
    }
  }

  // Never send automatically. Keep only the member ID, selected state and
  // expected revision on this device. No roster, names or positions.
  Future<void> _restore() async {
    final key = widget.draftKey;
    final id = current?.id;
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (!mounted || current?.id != id || _draft.isNotEmpty || raw == null) {
        return;
      }
      final data = jsonDecode(raw);
      if (id == null || data['stop'] != id) {
        await prefs.remove(key);
        return;
      }
      final restored = <int, RollMark>{
        for (final m in data['marks'])
          if (_states.containsKey(m['state']))
            m['member'] as int: (
              state: m['state'] as String,
              version: m['version'] as int,
            ),
      };
      setState(() {
        _draft.addAll(restored);
        _prune(current!);
      });
    } catch (_) {
      if (mounted) setState(() => _notice = 'Brouillon local indisponible.');
    }
  }

  void _prune(RollCall stop) {
    final prior = _draft.length;
    _draft.removeWhere((id, draft) {
      final rider = group.byId(id);
      return rider == null ||
          !stop.canMark(group, rider) ||
          stop.marks[id]?.state == draft.state;
    });
    if (prior != _draft.length) _persist();
  }

  Future<void> _persist() async {
    final key = widget.draftKey;
    if (key == null) return;
    final raw = _draft.isEmpty
        ? null
        : jsonEncode({
            'stop': current!.id,
            'marks': [
              for (final e in _draft.entries)
                {
                  'member': e.key,
                  'state': e.value.state,
                  'version': e.value.version,
                },
            ],
          });
    try {
      final prefs = await SharedPreferences.getInstance();
      final success = raw == null
          ? await prefs.remove(key)
          : await prefs.setString(key, raw);
      if (success) return;
    } catch (_) {
      // The in-memory draft can still be submitted from this page.
    }
    if (mounted) {
      setState(
        () => _notice = 'Brouillon disponible uniquement sur cet écran.',
      );
    }
  }

  Future<void> _choose(RollCall stop, RideMember rider) async {
    final draft = _draft[rider.id];
    final received = stop.marks[rider.id];
    final selected = (draft ?? received)?.state;
    final choice = await showGroupSheet<String>(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RideSheetHeader(
            title: rider.name,
            subtitle: stop.name,
            icon: Icons.how_to_reg_rounded,
          ),
          if (draft != null && _changed(rider.id, draft))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Réponse reçue par le club · ${_states[received?.state] ?? 'Sans réponse'}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          for (final entry in _states.entries)
            RideSheetOption(
              title: entry.value,
              icon: switch (entry.key) {
                'here' => Icons.check_circle_outline_rounded,
                'pending' => Icons.schedule_rounded,
                'left' => Icons.call_split_rounded,
                _ => Icons.flag_outlined,
              },
              selected: selected == entry.key,
              onTap: () => Navigator.pop(context, entry.key),
            ),
          if (draft != null)
            TextButton.icon(
              onPressed: () => Navigator.pop(context, 'discard'),
              icon: const Icon(Icons.undo_rounded),
              label: const Text('Effacer la réponse locale'),
            ),
        ],
      ),
    );
    if (!mounted || choice == null || current?.id != stop.id) return;
    final member = group.byId(rider.id);
    if (member == null || !current!.canMark(group, member)) return;
    setState(() {
      if (choice == 'discard' || current!.marks[rider.id]?.state == choice) {
        _draft.remove(rider.id);
      } else {
        _draft[rider.id] = (
          state: choice,
          // Keep the revision the rider saw, even if a refresh arrived over the sheet.
          version: received?.version ?? 0,
        );
      }
    });
    _persist();
  }

  bool _changed(int id, RollMark draft) =>
      draft.version != (current?.marks[id]?.version ?? 0);

  Future<void> _send(RollCall stop) async {
    if (_sending ||
        !await confirmGroupStop(context, 'Envoyer le pointage') ||
        !mounted) {
      return;
    }
    setState(() => _sending = true);
    for (final e in _draft.entries.toList()) {
      if (!mounted || current?.id != stop.id || _changed(e.key, e.value)) break;
      final error = await widget.save({
        'action': 'mark',
        'id': stop.id,
        'target': e.key,
        'state': e.value.state,
        'version': e.value.version,
      });
      if (!mounted || error != null || current?.id != stop.id) break;
      setState(() => _draft.remove(e.key));
      await _persist();
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _start() async {
    final result = await showGroupSheet<BoardData>(
      context,
      _NewStop(widget.data.steps),
    );
    if (result != null &&
        mounted &&
        await confirmGroupStop(context, 'Ouvrir cet appel ?') &&
        mounted) {
      await widget.save(result);
    }
  }

  Future<void> _end(RollCall stop) async {
    if (await confirmGroupStop(context, 'Clôturer l’appel pour tous ?') &&
        mounted) {
      await widget.save({'action': 'endStop', 'id': stop.id});
    }
  }

  Widget _row(RollCall stop, RideMember member) {
    final draft = stop.closed ? null : _draft[member.id];
    final mark = stop.marks[member.id];
    final state = mark?.state;
    final conflict = draft != null && _changed(member.id, draft);
    final edit = stop.canMark(group, member);
    final cycling = (widget.data.stepActivities[stop.step] ?? 'moto') != 'moto';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final role = cycling && member.duty == 'rider' ? 'Cycliste' : member.role;
    final local = draft != null;
    final accent = conflict
        ? colors.error
        : local
        ? colors.tertiary
        : colors.secondary;
    final status = _states[state] ?? 'Sans réponse';
    return Material(
      color: local ? accent.withValues(alpha: .09) : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: edit ? () => _choose(stop, member) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            spacing: 10,
            children: [
              if (MediaQuery.textScalerOf(context).scale(14) <= 19)
                Icon(
                  member.pilot == null
                      ? cycling
                            ? Icons.directions_bike_rounded
                            : Icons.two_wheeler_rounded
                      : Icons.person_outline_rounded,
                  size: 22,
                  color: state == null && !local
                      ? colors.onPrimaryContainer
                      : accent,
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 3,
                  children: [
                    Text(
                      member.id == group.self
                          ? '${member.name} · Vous'
                          : member.name,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      !local
                          ? '$role · $status'
                          : conflict
                          ? '$role · Club · $status'
                          : role,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    if (draft != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          '${conflict ? 'À revoir' : 'Sur ce téléphone'} · ${_states[draft.state]}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: accent,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (edit)
                Icon(
                  conflict
                      ? Icons.warning_amber_rounded
                      : local
                      ? Icons.cloud_upload_outlined
                      : Icons.edit_outlined,
                  color: accent,
                  size: 19,
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _caption(RollCall call) {
    final time = DateFormat('dd/MM · HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(call.at));
    final step = widget.data.steps[call.step];
    return step == null ? time : '$time · $step';
  }

  @override
  Widget build(BuildContext context) {
    final stop = current;
    final manager = group.me.organizer && group.live;
    final conflict = _draft.entries.any((e) => _changed(e.key, e.value));
    final theme = Theme.of(context);
    return AbsorbPointer(
      absorbing: _sending,
      child: ListView(
        padding: const EdgeInsets.all(14),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_notice != null) Text(_notice!),
          if (stop == null) ...[
            const Text(
              'Aucun appel en cours. Chaque pause a son propre pointage.',
            ),
            if (manager) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.add),
                label: const Text('Ouvrir un appel'),
              ),
            ],
          ] else ...[
            EventPanel(
              highlighted: true,
              child: Column(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(stop.name, style: theme.textTheme.titleLarge),
                  Text(_caption(stop), style: theme.textTheme.bodySmall),
                  const EventSectionTitle('Présences reçues'),
                  Text(
                    callSummary(
                      stop,
                      group.members,
                      widget.data.stepActivities[stop.step],
                    ),
                    style: theme.textTheme.titleSmall,
                  ),
                  const Text(
                    'À l’arrêt, touchez un nom pour le pointer. Le GPS ne compte personne automatiquement.',
                  ),
                  if (_draft.isNotEmpty) ...[
                    Text(
                      'Sur ce téléphone · ${_draft.length} à envoyer',
                      style: TextStyle(color: theme.colorScheme.tertiary),
                    ),
                    if (conflict)
                      Text(
                        'Le pointage a changé. Vérifiez les réponses « À revoir » avant l’envoi.',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    FilledButton.icon(
                      icon: const Icon(Icons.cloud_upload_outlined),
                      onPressed: conflict ? null : () => _send(stop),
                      label: const Text('Envoyer le pointage'),
                    ),
                  ],
                ],
              ),
            ),
            for (final pace in ridePaces.entries)
              if (group.forPace(pace.key) case final members
                  when members.isNotEmpty) ...[
                const SizedBox(height: 12),
                EventPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      EventSectionTitle(pace.value),
                      const SizedBox(height: 6),
                      Text(
                        callSummary(
                          stop,
                          members,
                          widget.data.stepActivities[stop.step],
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final m in members) _row(stop, m),
                    ],
                  ),
                ),
              ],
            if (manager) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _draft.isEmpty ? () => _end(stop) : null,
                child: const Text('Clôturer l’appel'),
              ),
            ],
          ],
          if (widget.data.stops.any((s) => s.closed)) ...[
            const SizedBox(height: 20),
            const EventSectionTitle('Appels clôturés'),
            for (final old in widget.data.stops.where((s) => s.closed))
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: EventPanel(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    iconColor: theme.colorScheme.secondary,
                    shape: const Border(),
                    title: Text(old.name, style: theme.textTheme.titleSmall),
                    subtitle: Text(_caption(old)),
                    children: [
                      for (final m in group.members)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: _row(old, m),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _NewStop extends StatefulWidget {
  final Map<int, String> steps;
  const _NewStop(this.steps);
  @override
  State<_NewStop> createState() => _NewStopState();
}

class _NewStopState extends State<_NewStop> {
  String _name = '';
  int? _step;
  @override
  Widget build(BuildContext context) => Column(
    spacing: 12,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const RideSheetHeader(title: 'Ouvrir un appel'),
      TextField(
        maxLength: 100,
        decoration: const InputDecoration(labelText: 'Nom de la pause'),
        onChanged: (v) => setState(() => _name = v.trim()),
      ),
      if (widget.steps.isNotEmpty)
        RideChoiceField<int?>(
          label: 'Étape',
          icon: Icons.route_outlined,
          value: _step,
          options: {null: 'Sans étape', ...widget.steps},
          onChanged: (v) => setState(() => _step = v),
        ),
      FilledButton(
        onPressed: _name.isEmpty || _name.length > 100
            ? null
            : () => Navigator.pop(context, <String, dynamic>{
                'action': 'startStop',
                'text': _name,
                if (_step != null) 'step': _step,
              }),
        child: const Text('Continuer'),
      ),
    ],
  );
}
