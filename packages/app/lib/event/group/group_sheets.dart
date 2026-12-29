import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'group_board.dart';
import 'ride_group.dart';

Future<Map<String, dynamic>?> groupSheet(BuildContext context, Widget sheet) =>
    showGroupSheet<Map<String, dynamic>>(context, sheet);

Future<T?> showGroupSheet<T>(BuildContext context, Widget sheet) =>
    showRideSheet<T>(
      context: context,
      builder: (_) => SingleChildScrollView(child: sheet),
    );

class _Choice extends StatelessWidget {
  const _Choice(this.label, this.selected, this.onTap);
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: (selected ? c.secondary : c.onPrimary).withValues(
          alpha: selected ? 0.14 : .05,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(
            color: (selected ? c.secondary : c.onPrimary).withValues(
              alpha: selected ? 0.55 : .10,
            ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? c.secondary : c.onPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AttendanceSheet extends StatefulWidget {
  final RideGroup group;
  final RideMember member;
  const AttendanceSheet({super.key, required this.group, required this.member});
  @override
  State<AttendanceSheet> createState() => _AttendanceSheetState();
}

class _AttendanceSheetState extends State<AttendanceSheet> {
  int? delay;

  void submit(String value) => Navigator.pop(context, <String, dynamic>{
    'action': 'attendance',
    'target': widget.member.id,
    'value': value,
    if (value == 'late') 'minutes': delay,
  });

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    final start = widget.group.start;
    final now = widget.group.now;
    final reference = start > now ? start : now;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        RideSheetHeader(
          title: 'Ma présence',
          icon: Icons.how_to_reg_rounded,
          subtitle: member.late
              ? 'Arrivée annoncée à ${groupClock(member.arrival!)}'
              : member.checkedIn
              ? 'Vous avez confirmé votre présence.'
              : 'Départ prévu à ${groupClock(start)}',
        ),
        if (!member.checkedIn)
          FilledButton.icon(
            onPressed: () => submit('here'),
            icon: const Icon(Icons.how_to_reg_rounded),
            label: const Text('Je suis sur place'),
          ),
        const Divider(),
        Text(
          start > now ? 'Mon retard sur le départ' : 'J’arrive dans…',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final minutes in [5, 10, 15, 30, 45, 60])
              _Choice(
                '$minutes min',
                delay == minutes,
                () => setState(() => delay = minutes),
              ),
          ],
        ),
        if (delay != null)
          FilledButton(
            onPressed: () => submit('late'),
            child: Text(
              'Annoncer mon arrivée à ${groupClock(reference + delay! * 60000)}',
              textAlign: TextAlign.center,
            ),
          ),
        if (member.attendance != 'pending')
          TextButton(
            onPressed: () => submit('pending'),
            child: const Text('Retirer ma déclaration'),
          ),
      ],
    );
  }
}

class AssignmentSheet extends StatefulWidget {
  final RideGroup group;
  final RideMember member;
  const AssignmentSheet({super.key, required this.group, required this.member});
  @override
  State<AssignmentSheet> createState() => _AssignmentSheetState();
}

class _AssignmentSheetState extends State<AssignmentSheet> {
  RideMember get member => widget.member;
  RideGroup get group => widget.group;
  late String pace = member.pace, duty = member.duty;
  late bool passenger = member.pilot != null;
  late int? pilot = member.pilot;
  late final available = group.pilotsFor(member.id);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final companion = group.passenger(member.id);
    final driver = group.byId(pilot);
    final former = passenger ? null : group.holder(pace, duty);
    final replace = former != null && former.id != member.id;
    final canPair = companion == null && available.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        RideSheetHeader(title: member.name, icon: Icons.groups_rounded),
        Text('Équipage', style: theme.textTheme.titleSmall),
        if (group.live)
          OutlinedButton.icon(
            icon: const Icon(Icons.swap_horiz_rounded),
            label: const Text('Transfert et relève'),
            onPressed: () => Navigator.pop(context, <String, dynamic>{
              'action': 'openCrew',
              'target': member.pilot ?? member.id,
            }),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Choice(
              'Pilote',
              !passenger,
              () => setState(() => passenger = false),
            ),
            if (canPair)
              _Choice(
                'Passager',
                passenger,
                () => setState(() => passenger = true),
              ),
          ],
        ),
        if (companion != null)
          Text(
            '${companion.name} accompagne ce pilote et suivra son rythme. Pour changer de pilote, modifiez la fiche du passager.',
            style: TextStyle(color: c.onPrimaryContainer),
          )
        else if (!canPair)
          Text(
            'Aucun pilote disponible pour accueillir un passager.',
            style: TextStyle(color: c.onPrimaryContainer),
          ),
        if (passenger) ...[
          Text('Choisir son pilote', style: theme.textTheme.titleSmall),
          DropdownButton<int>(
            isExpanded: true,
            value: pilot,
            dropdownColor: c.primaryContainer,
            hint: const Text('Pilotes disponibles'),
            items: [
              for (final p in available)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) => setState(() => pilot = id),
          ),
          if (driver != null)
            Text(
              'Rythme du pilote · ${ridePaces[driver.pace]}',
              style: TextStyle(color: c.secondary),
            ),
        ] else ...[
          Text('Rythme', style: theme.textTheme.titleSmall),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in ridePaces.entries)
                _Choice(
                  p.value,
                  pace == p.key,
                  () => setState(() => pace = p.key),
                ),
            ],
          ),
          Text('Rôle sur la route', style: theme.textTheme.titleSmall),
          Text(
            'L’ouvreur guide le groupe et le serre-file ferme la marche. '
            'Ces rôles ne changent pas les droits de gestion de la sortie.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: c.onPrimaryContainer,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in rideDuties.entries)
                _Choice(
                  d.key == 'rider' ? 'En groupe' : d.value,
                  duty == d.key,
                  () => setState(() => duty = d.key),
                ),
            ],
          ),
          if (replace)
            Text(
              '${former.name} restera dans ce groupe comme pilote et cédera son rôle à ${member.name}.',
              style: TextStyle(color: c.tertiary),
            ),
        ],
        FilledButton(
          onPressed: passenger && driver == null
              ? null
              : () => Navigator.pop(context, <String, dynamic>{
                  'action': 'assign',
                  'target': member.id,
                  'pace': passenger ? driver!.pace : pace,
                  'duty': passenger ? 'rider' : duty,
                  if (passenger) 'pilot': pilot,
                  if (replace) 'replace': former.id,
                }),
          child: Text(
            replace ? 'Remplacer ${former.name}' : 'Enregistrer',
            textAlign: TextAlign.center,
          ),
        ),
        if (!group.draft && member.id != group.self) ...[
          const Divider(),
          Text(
            member.checkedIn
                ? 'Présence confirmée'
                : member.late
                ? 'Retard annoncé · ${groupClock(member.arrival!)}'
                : 'Présence à confirmer',
            style: TextStyle(color: c.onPrimaryContainer),
          ),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context, <String, dynamic>{
              'action': 'attendance',
              'target': member.id,
              'value': member.checkedIn ? 'pending' : 'here',
            }),
            icon: Icon(
              member.checkedIn ? Icons.undo_rounded : Icons.how_to_reg_rounded,
              color: c.secondary,
            ),
            label: Text(
              member.checkedIn
                  ? 'Annuler le pointage'
                  : 'Confirmer sa présence',
              style: TextStyle(color: c.onPrimary),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ],
    );
  }
}
