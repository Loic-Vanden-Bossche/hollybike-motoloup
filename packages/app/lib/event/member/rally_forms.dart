import 'package:flutter/services.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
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
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const RideSheetHeader(
          title: 'Code de passage',
          icon: Icons.flag_outlined,
        ),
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
          decoration: buildGlassInputDecoration(
            context,
            labelText: 'Ou saisir le code',
          ),
          onChanged: (value) => setState(() {
            input = value;
            error = null;
          }),
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: scanning || input.trim().isEmpty
              ? null
              : () => _accept(input),
          child: const Text('Valider le code'),
        ),
      ],
    ),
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
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const RideSheetHeader(title: 'Mon équipe', icon: Icons.groups_outlined),
        const Text(
          'Rejoignez une équipe avant son premier passage ou créez la vôtre.',
        ),
        TextFormField(
          onChanged: (value) => setState(() => name = value.trim()),
          maxLength: 40,
          decoration: buildGlassInputDecoration(
            context,
            labelText: 'Nom de l’équipe',
          ),
        ),
        FilledButton(
          onPressed: name.length < 2
              ? null
              : () => Navigator.pop(context, name),
          child: const Text('Choisir ce nom'),
        ),
        for (final team in widget.teams)
          OutlinedButton(
            onPressed: () => Navigator.pop(context, team),
            child: Text('Rejoindre $team', textAlign: TextAlign.center),
          ),
      ],
    ),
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
  ) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Text(clubDate(value.millisecondsSinceEpoch)),
    trailing: const Icon(Icons.schedule),
    onTap: () async {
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
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          const RideSheetHeader(
            title: 'Nouvelle étape',
            icon: Icons.explore_outlined,
          ),
          TextFormField(
            maxLength: 80,
            decoration: buildGlassInputDecoration(
              context,
              labelText: 'Nom du poste',
            ),
            onChanged: (v) => setState(() => name = v.trim()),
          ),
          TextFormField(
            minLines: 2,
            maxLines: 5,
            maxLength: 500,
            decoration: buildGlassInputDecoration(
              context,
              labelText: 'Énigme ou indice',
            ),
            onChanged: (v) => setState(() => clue = v.trim()),
          ),
          DropdownButtonFormField<int>(
            initialValue: 0,
            isExpanded: true,
            decoration: buildGlassInputDecoration(
              context,
              labelText: 'Permanence',
            ),
            items: [
              const DropdownMenuItem(value: 0, child: Text('Sans bénévole')),
              for (final e in widget.people.entries)
                DropdownMenuItem(
                  value: e.key,
                  child: Text(e.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (id) => setState(() => volunteer = id == 0 ? null : id),
          ),
          if (shift) ...[
            _time('Début', from, (value) => from = value),
            _time('Fin', until, (value) => until = value),
            if (!valid)
              const Text(
                'Vérifiez les horaires. La permanence peut durer sept jours au maximum.',
              ),
          ],
          FilledButton(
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
        ],
      ),
    );
  }
}
