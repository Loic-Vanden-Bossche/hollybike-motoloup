import 'dart:convert';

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
    final choice = await showGroupSheet<String>(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RideSheetHeader(title: rider.name, subtitle: stop.name),
          for (final entry in _states.entries)
            ListTile(
              title: Text(entry.value),
              trailing:
                  (_draft[rider.id] ?? stop.marks[rider.id])?.state == entry.key
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(context, entry.key),
            ),
          if (_draft.containsKey(rider.id))
            TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              child: const Text('Effacer la réponse locale'),
            ),
        ],
      ),
    );
    if (!mounted || choice == null || current?.id != stop.id) return;
    setState(() {
      if (choice == 'discard' || stop.marks[rider.id]?.state == choice) {
        _draft.remove(rider.id);
      } else {
        _draft[rider.id] = (
          state: choice,
          version: stop.marks[rider.id]?.version ?? 0,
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
    final draft = _draft[member.id];
    final mark = stop.marks[member.id];
    final state = mark?.state;
    final conflict = draft != null && _changed(member.id, draft);
    final edit = stop.canMark(group, member);
    final cycling = (widget.data.stepActivities[stop.step] ?? 'moto') != 'moto';
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        member.pilot == null
            ? cycling
                  ? Icons.directions_bike
                  : Icons.two_wheeler_rounded
            : Icons.person_outline_rounded,
      ),
      title: Text(
        member.id == group.self ? '${member.name} · Vous' : member.name,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${cycling && member.duty == 'rider' ? 'Cycliste' : member.role} · ${_states[state] ?? 'Sans réponse'}',
          ),
          if (draft != null)
            Text(
              '${conflict ? 'À revoir' : 'Sur ce téléphone'} · ${_states[draft.state]}',
              style: TextStyle(
                color: conflict ? colors.error : colors.tertiary,
              ),
            ),
        ],
      ),
      trailing: edit ? const Icon(Icons.edit_outlined, size: 19) : null,
      onTap: edit ? () => _choose(stop, member) : null,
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
              ExpansionTile(
                title: Text(old.name),
                subtitle: Text(_caption(old)),
                children: [
                  for (final m in group.members)
                    ListTile(
                      title: Text(m.name),
                      subtitle: Text(
                        _states[old.marks[m.id]?.state] ?? 'Sans réponse',
                      ),
                    ),
                ],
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
        DropdownButtonFormField<int>(
          initialValue: 0,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Étape'),
          items: [
            const DropdownMenuItem(value: 0, child: Text('Sans étape')),
            for (final e in widget.steps.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => _step = v == 0 ? null : v,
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
