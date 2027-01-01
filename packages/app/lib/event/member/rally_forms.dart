import 'package:flutter/services.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/inputs/glass_picker_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'club_page.dart';

class RallyScanner extends StatefulWidget {
  const RallyScanner({super.key});
  @override
  State<RallyScanner> createState() => _ScannerState();
}

class _ScannerState extends State<RallyScanner> {
  String? error;
  String input = '';
  bool scanning = false;

  void _accept(String raw) {
    final code = raw.trim().toUpperCase();
    // A code is data, never a URL or an instruction to open another app.
    if (!RegExp(r'^[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{10}$').hasMatch(code)) {
      setState(() => error = 'Saisissez les 10 caractères du poste.');
    } else {
      Navigator.pop(context, code);
    }
  }

  Future<void> _scan() async {
    setState(() => scanning = true);
    try {
      FocusScope.of(context).unfocus();
      final raw = await const MethodChannel('com.hollybike/qr')
          .invokeMethod<String>('scan');
      if (raw != null && mounted && ModalRoute.isCurrentOf(context) == true) {
        _accept(raw);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Caméra indisponible. Saisissez le code du poste.',
        );
      }
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) => RideSheetForm(
    title: 'Code de passage',
    icon: Icons.flag_outlined,
    footer: FilledButton(
      onPressed: scanning || input.trim().isEmpty ? null : () => _accept(input),
      child: const Text('Valider le code'),
    ),
    children: [
      OutlinedButton.icon(
        onPressed: scanning ? null : _scan,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scanner le code QR', textAlign: TextAlign.center),
      ),
      TextField(
        maxLength: 10,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.done,
        onSubmitted: scanning ? null : _accept,
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 1.4),
        decoration: buildGlassInputDecoration(
          context,
          labelText: 'Ou saisir le code',
        ).copyWith(errorText: error),
        onChanged: (value) => setState(() {
          input = value;
          error = null;
        }),
      ),
    ],
  );
}

class RallyTeam extends StatefulWidget {
  final List<String> teams;
  const RallyTeam(this.teams, {super.key});
  @override
  State<RallyTeam> createState() => _TeamState();
}

class _TeamState extends State<RallyTeam> {
  String name = '';
  @override
  Widget build(BuildContext context) => RideSheetForm(
    title: 'Mon équipe',
    icon: Icons.groups_outlined,
    subtitle:
        'Rejoignez une équipe avant son premier passage ou créez la vôtre.',
    footer: FilledButton(
      onPressed: name.length < 2 ? null : () => Navigator.pop(context, name),
      child: const Text('Choisir ce nom'),
    ),
    children: [
      TextFormField(
        onChanged: (value) => setState(() => name = value.trim()),
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: buildGlassInputDecoration(
          context,
          labelText: 'Nom de l’équipe',
        ),
      ),
      if (widget.teams.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final team in widget.teams)
              RideSheetOption(
                title: 'Rejoindre $team',
                icon: Icons.group_add_outlined,
                onTap: () => Navigator.pop(context, team),
              ),
          ],
        ),
    ],
  );
}

class RallyEditor extends StatefulWidget {
  final DateTime start;
  final Map<int, String> people;
  const RallyEditor(this.start, this.people, {super.key});
  @override
  State<RallyEditor> createState() => _EditorState();
}

class _EditorState extends State<RallyEditor> {
  String name = '', clue = '';
  int? volunteer;
  late DateTime from = widget.start.toLocal(),
      until = from.add(const Duration(hours: 2));

  Widget _time(
    String label,
    DateTime value,
    ValueChanged<DateTime> change,
  ) => GlassPickerField(
    labelText: label,
    text: clubDate(value.millisecondsSinceEpoch),
    icon: Icons.event_outlined,
    onTap: () async {
      FocusScope.of(context).unfocus();
      final day = await showDatePicker(
        context: context,
        initialDate: value,
        firstDate: widget.start.toLocal().subtract(const Duration(days: 1)),
        lastDate: widget.start.toLocal().add(const Duration(days: 60)),
      );
      if (day == null || !mounted) return;
      final minute = await pickMinute(context, value.hour * 60 + value.minute);
      if (minute != null && mounted) {
        setState(
          () => change(
            DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60),
          ),
        );
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    final shift = volunteer != null;
    final valid =
        until.isAfter(from) &&
        until.difference(from) <= const Duration(days: 7) &&
        !from.isBefore(widget.start.subtract(const Duration(days: 1)));
    return RideSheetForm(
      title: 'Nouvelle étape',
      icon: Icons.explore_outlined,
      footer: FilledButton(
        onPressed: name.isEmpty || clue.isEmpty || shift && !valid
            ? null
            : () => Navigator.pop(context, {
                'action': 'add',
                'name': name,
                'clue': clue,
                if (shift) ...{
                  'volunteer': volunteer,
                  'from': from.millisecondsSinceEpoch,
                  'until': until.millisecondsSinceEpoch,
                },
              }),
        child: const Text('Ajouter l’étape'),
      ),
      children: [
        TextFormField(
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: buildGlassInputDecoration(
            context,
            labelText: 'Nom du poste',
          ),
          onChanged: (v) => setState(() => name = v.trim()),
        ),
        TextFormField(
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          maxLines: 5,
          maxLength: 500,
          decoration: buildGlassInputDecoration(
            context,
            labelText: 'Énigme ou indice',
          ),
          onChanged: (v) => setState(() => clue = v.trim()),
        ),
        RideChoiceField<int>(
          value: volunteer ?? 0,
          label: 'Permanence',
          icon: Icons.volunteer_activism_outlined,
          options: {0: 'Sans bénévole', ...widget.people},
          onChanged: (id) => setState(() => volunteer = id == 0 ? null : id),
        ),
        if (shift) ...[
          _time('Début', from, (value) => from = value),
          _time('Fin', until, (value) => until = value),
          if (!valid)
            Semantics(
              liveRegion: true,
              child: Text(
                'Vérifiez les horaires. La permanence peut durer sept jours au maximum.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ],
    );
  }
}
