import 'package:hollybike/ui/widgets/inputs/glass_picker_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'coordination.dart';
import 'group_finish.dart';
import 'group_sheets.dart';
import 'outing_board.dart';
import 'ride_group.dart';

Future<void> editDay(
  BuildContext context,
  Widget sheet,
  DaySubmit submit,
  String title,
) async {
  final change = await groupSheet(context, sheet);
  if (change != null && context.mounted) await submit(title, change);
}

Widget _pick<T>(
  IconData icon,
  String label,
  T? value,
  Map<T, String> values,
  ValueChanged<T> change,
) => RideChoiceField<T?>(
  label: label,
  icon: icon,
  value: value,
  options: values,
  onChanged: (v) {
    if (v != null) change(v);
  },
);

Widget _text(
  String label,
  String? initial,
  ValueChanged<String> change, {
  int limit = 80,
}) => TextFormField(
  initialValue: initial,
  maxLength: limit,
  decoration: InputDecoration(labelText: label, counterText: ''),
  textCapitalization: TextCapitalization.sentences,
  onChanged: change,
);

class _Clock extends StatelessWidget {
  final String label;
  final int value, start;
  final ValueChanged<int> change;
  const _Clock(this.label, this.value, this.start, this.change);

  Future<void> _select(BuildContext context) async {
    final current = DateTime.fromMillisecondsSinceEpoch(value);
    final first = DateTime.fromMillisecondsSinceEpoch(start);
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: current.isBefore(first) ? current : first,
      lastDate: (current.isAfter(first) ? current : first).add(
        const Duration(days: 60),
      ),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !context.mounted) return;
    change(
      DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ).millisecondsSinceEpoch,
    );
  }

  @override
  Widget build(BuildContext context) => GlassPickerField(
    labelText: label,
    text: finishTime(value),
    icon: Icons.schedule_rounded,
    onTap: () => _select(context),
  );
}

class DepartureEditor extends StatefulWidget {
  final Coordination day;
  final OutingBoard board;
  final Departure? current;
  const DepartureEditor(this.day, this.board, {super.key, this.current});
  @override
  State<DepartureEditor> createState() => _DepartureEditorState();
}

class _DepartureEditorState extends State<DepartureEditor> {
  Departure? get old => widget.current;
  RideGroup get group => widget.board.group;
  late String name = old?.name ?? '',
      meeting = old?.meeting ?? widget.day.meeting ?? '',
      kind = old?.kind ?? 'approach',
      pace = old?.pace ?? 'main';
  late int depart = old?.depart ?? group.start,
      at = old?.at ?? widget.day.at ?? depart + 3600000;
  late int? step = old?.step ?? widget.board.steps.keys.firstOrNull,
      lead = old?.lead,
      sweep = old?.sweep;
  late int order = old == null
      ? widget.day.branches.length
      : widget.day.branches.indexOf(old!);
  late final members = <int>{...?old?.members};

  @override
  Widget build(BuildContext context) {
    final cycling = (widget.board.stepActivities[step] ?? 'moto') != 'moto';
    final pilots = <int, String>{
      for (final m in group.members)
        if (m.pilot == null &&
            (!cycling || group.passenger(m.id) == null) &&
            (widget.day.forMember(m.id) == null ||
                old?.members.contains(m.id) == true))
          m.id: [
            m.name,
            if (group.passenger(m.id) case final passenger?) passenger.name,
          ].join(' + '),
    };
    final valid =
        name.trim().isNotEmpty &&
        meeting.trim().isNotEmpty &&
        at > depart &&
        (cycling || kind != 'summit') &&
        (sweep == null || pilots.containsKey(sweep)) &&
        pilots.containsKey(lead) &&
        lead != sweep &&
        widget.board.steps.containsKey(step);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        RideSheetHeader(
          title: old == null ? 'Ajouter un départ' : 'Modifier le départ',
          subtitle: 'Chaque groupe suit une étape de l’itinéraire. Les équipages restent ensemble.',
        ),
        _text('Ville ou nom du départ', name, (v) => setState(() => name = v)),
        _pick(
          Icons.alt_route_rounded,
          'Type de parcours',
          kind,
          branchKinds,
          (v) => setState(() => kind = v),
        ),
        _pick(Icons.route_outlined, 'Étape à suivre', step, {
          for (final entry in widget.board.steps.entries)
            entry.key:
                '${entry.value} · ${activityName(widget.board.stepActivities[entry.key] ?? 'moto')}',
        }, (v) => setState(() => step = v)),
        if (!cycling && kind == 'summit')
          const Text('Sélectionnez une étape à vélo pour le sommet.'),
        if (cycling)
          const Text('Les binômes moto restent sur les parcours moto.'),
        if (widget.day.branches.isNotEmpty)
          _pick(
            Icons.format_list_numbered_rounded,
            'Ordre sur la frise',
            order,
            {
              for (
                int i = 0;
                i < widget.day.branches.length + (old == null ? 1 : 0);
                i++
              )
                i: 'Position ${i + 1}',
            },
            (v) => setState(() => order = v),
          ),
        _pick(
          Icons.speed_rounded,
          'Allure',
          pace,
          ridePaces,
          (v) => setState(() => pace = v),
        ),
        _Clock(
          'Départ',
          depart,
          group.start,
          (v) => setState(() => depart = v),
        ),
        _text(
          kind == 'summit'
              ? 'Sommet ou point de regroupement'
              : 'Première jonction',
          meeting,
          (v) => setState(() => meeting = v),
        ),
        _Clock(
          'Heure de jonction',
          at,
          group.start,
          (v) => setState(() => at = v),
        ),
        if (at <= depart) const Text('La jonction doit suivre le départ.'),
        if (pilots.isEmpty)
          const Text(
            'Aucun pilote ou cycliste disponible. Vérifiez les départs existants.',
          ),
        _pick(
          Icons.flag_outlined,
          'Ouvreur',
          lead,
          pilots,
          (v) => setState(() {
            lead = v;
            members.add(v);
            if (sweep == v) sweep = null;
          }),
        ),
        _pick(
          Icons.person_pin_outlined,
          'Serre-file',
          sweep ?? 0,
          {
            0: 'Aucun',
            for (final p in pilots.entries)
              if (p.key != lead) p.key: p.value,
          },
          (v) => setState(() {
            sweep = v == 0 ? null : v;
            if (v != 0) members.add(v);
          }),
        ),
        Text('Équipages', style: Theme.of(context).textTheme.titleMedium),
        for (final p in pilots.entries)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(p.value),
            value: members.contains(p.key) || lead == p.key || sweep == p.key,
            onChanged:
                p.key == lead ||
                    p.key == sweep ||
                    group.live && old?.members.contains(p.key) == true
                ? null
                : (v) => setState(() {
                    v == true ? members.add(p.key) : members.remove(p.key);
                  }),
          ),
        FilledButton(
          onPressed: !valid
              ? null
              : () => Navigator.pop(context, <String, dynamic>{
                  'action': 'branch',
                  'order': order,
                  'id': ?old?.id,
                  'name': name.trim(),
                  'kind': kind,
                  'pace': pace,
                  'step': step,
                  'depart': depart,
                  'meeting': meeting.trim(),
                  'at': at,
                  'lead': lead,
                  'sweep': ?sweep,
                  'members': [
                    for (final id in pilots.keys)
                      if (id == lead || id == sweep || members.contains(id)) id,
                  ],
                }),
          child: const Text('Enregistrer le départ'),
        ),
      ],
    );
  }
}

class MeetingEditor extends StatefulWidget {
  final Coordination day;
  final OutingBoard board;
  final String? proposed;
  const MeetingEditor(this.day, this.board, {super.key, this.proposed});
  @override
  State<MeetingEditor> createState() => _MeetingEditorState();
}

class _MeetingEditorState extends State<MeetingEditor> {
  late String meeting = widget.proposed ?? widget.day.meeting ?? '';
  late int at =
      widget.day.at ??
      widget.day.branches.firstOrNull?.at ??
      widget.board.group.start;
  late int? step = widget.day.commonStep, volunteer = widget.day.volunteer;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      const RideSheetHeader(
        title: 'Rendez-vous commun',
        subtitle:
            'Le bénévole reçoit les effectifs et les retards par pratique.',
      ),
      _text(
        'Lieu du déjeuner ou de la jonction',
        meeting,
        (v) => setState(() => meeting = v),
      ),
      _Clock(
        'Heure prévue',
        at,
        widget.board.group.start,
        (v) => setState(() => at = v),
      ),
      _pick(Icons.route_outlined, 'Étape après la jonction', step ?? 0, {
        0: 'Aucune',
        ...widget.board.steps,
      }, (v) => setState(() => step = v == 0 ? null : v)),
      _pick(Icons.restaurant_outlined, 'Responsable du repas', volunteer ?? 0, {
        0: 'Aucun',
        for (final m in widget.board.group.members) m.id: m.name,
      }, (v) => setState(() => volunteer = v == 0 ? null : v)),
      FilledButton(
        onPressed: meeting.trim().isEmpty
            ? null
            : () => Navigator.pop(context, <String, dynamic>{
                'action': 'meeting',
                'meeting': meeting.trim(),
                'at': at,
                'commonStep': ?step,
                'volunteer': ?volunteer,
              }),
        child: const Text('Préparer la consigne'),
      ),
    ],
  );
}

class BranchActionEditor extends StatefulWidget {
  final Coordination day;
  final OutingBoard board;
  final Departure branch;
  final String action, title;
  final int? target;
  const BranchActionEditor(
    this.day,
    this.board,
    this.branch,
    this.action,
    this.title, {
    super.key,
    this.target,
  });
  @override
  State<BranchActionEditor> createState() => _BranchActionEditorState();
}

class _BranchActionEditorState extends State<BranchActionEditor> {
  RideGroup get group => widget.board.group;
  Departure get b => widget.branch;
  String get action => widget.action;
  late int? target = widget.target;
  int? companion, to;
  String text = '', meeting = '';
  late int from = b.from ?? b.at;
  late int until = action == 'relay'
      ? group.now + 1800000
      : b.until ?? from + 900000;

  @override
  Widget build(BuildContext context) {
    final candidates = <int, String>{
      for (final m in group.members)
        if (b.members.contains(m.id) &&
            m.pilot == null &&
            (action != 'relay' || m.id != b.lead && m.id != b.sweep) &&
            (action != 'transfer' || m.id != b.lead && m.id != b.sweep))
          m.id: [
            m.name,
            if (group.passenger(m.id) case final p?) p.name,
          ].join(' + '),
    };
    final others = [
      for (final other in widget.day.branches)
        if (other.id != b.id && other.open && other.cycling == b.cycling) other,
    ];
    final dest = widget.day.branch(to);
    final valid = switch (action) {
      'eta' => from <= until,
      'transfer' => dest != null && candidates.containsKey(target),
      'relay' => candidates.containsKey(target) && until > group.now,
      'detach' =>
        candidates.containsKey(target) &&
            companion != null &&
            companion != target &&
            text.trim().isNotEmpty &&
            meeting.trim().isNotEmpty,
      _ => text.trim().isNotEmpty,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        RideSheetHeader(
          title: widget.title,
          subtitle: '${widget.day.title(b)} · ${b.meeting}',
        ),
        if ({'transfer', 'relay', 'detach'}.contains(action)) ...[
          if (candidates.isEmpty)
            const Text(
              'Aucun équipage éligible. Vérifiez les rôles du départ.',
            ),
          _pick(
            Icons.groups_outlined,
            action == 'relay' ? 'Remplaçant' : 'Équipage',
            target,
            candidates,
            (v) => setState(() {
              target = v;
              if (companion == v) companion = null;
            }),
          ),
        ],
        if (action == 'transfer') ...[
          if (others.isEmpty)
            const Text('Aucun autre départ compatible ouvert.'),
          _pick(Icons.fork_right_rounded, 'Nouveau départ', to, {
            for (final m in others) m.id: widget.day.title(m),
          }, (v) => setState(() => to = v)),
          if (dest != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final branch in [b, dest])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        '${widget.day.title(branch)}\n${branch.meeting}\n${finishTime(branch.at)}',
                      ),
                    ),
                  ),
              ],
            ),
          const Text(
            'Le changement attend les accords de l’équipage. Les signalements antérieurs gardent leurs destinataires.',
          ),
        ],
        if (action == 'detach') ...[
          _pick(Icons.person_outline_rounded, 'Accompagnant', companion, {
            for (final c in candidates.entries)
              if (c.key != target) c.key: c.value,
          }, (v) => setState(() => companion = v)),
          _text('Point de retour', meeting, (v) => setState(() => meeting = v)),
        ],
        if ({'close', 'ready', 'detach'}.contains(action))
          _text('Motif', text, (v) => setState(() => text = v), limit: 120),
        if (action == 'eta')
          _Clock(
            'Arrivée au plus tôt',
            from,
            group.start,
            (v) => setState(() => from = v),
          ),
        if (action == 'relay')
          Text(
            [
              widget.board.steps[b.step] ?? b.name,
              'Vers ${b.meeting}',
              '${widget.day.count(b, group).missing} réponses attendues',
              '${widget.day.requests.where((r) => r.branch == b.id).length} demandes ouvertes',
              for (final plan in widget.board.plans)
                if (plan.published && plan.step == b.step)
                  'Plan B · version ${plan.version} · ${b.members.where((m) => !plan.confirmed.contains(m)).length} confirmations attendues',
              for (final post in widget.board.posts)
                if (post.required && post.branch == b.id)
                  'Consigne · version ${post.version} · ${b.members.where((m) => m != post.author && !post.confirmed.contains(m)).length} confirmations attendues',
              'L’ouvreur actuel reste en place jusqu’à acceptation.',
            ].join('\n'),
          ),
        if (action == 'relay' || action == 'eta')
          _Clock(
            action == 'relay' ? 'Fin de la relève' : 'Arrivée au plus tard',
            until,
            group.start,
            (v) => setState(() => until = v),
          ),
        FilledButton(
          onPressed: !valid
              ? null
              : () => Navigator.pop(context, <String, dynamic>{
                  'action': action,
                  'branch': b.id,
                  if (action == 'eta') 'from': from,
                  if (action == 'eta' || action == 'relay') 'until': until,
                  if (action == 'ready') 'state': 'blocked',
                  if (text.trim().isNotEmpty) 'text': text.trim(),
                  if (action == 'detach') 'meeting': meeting.trim(),
                  'target': ?target,
                  'companion': ?companion,
                  'to': ?to,
                }),
          child: Text(widget.title),
        ),
      ],
    );
  }
}
