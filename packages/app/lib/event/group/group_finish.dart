import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/event_workspace.dart';
import 'outing_board.dart';
import 'signal_sheet.dart';

String finishTime(int time) =>
    DateFormat('dd/MM · HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(time));

class GroupFinish extends StatelessWidget {
  final OutingBoard data;
  final BoardSave save;

  const GroupFinish({super.key, required this.data, required this.save});

  Future<void> _extend(BuildContext context, int finish, int minutes) async {
    final until = finish + Duration(minutes: minutes).inMilliseconds;
    if (await confirmGroupStop(
          context,
          'Prolonger jusqu’au ${finishTime(until)} ?',
        ) &&
        context.mounted) {
      await save({
        'action': 'extend',
        'minutes': minutes,
        'expectedFinish': finish,
      });
    }
  }

  Future<void> _agree(
    BuildContext context,
    int finish,
    int initial,
    bool allow,
  ) async {
    final end = finishTime(allow ? finish : initial);
    final decision = await showGlassConfirmationDialog(
      context: context,
      title: allow
          ? 'Prolonger mon autorisation GPS ?'
          : 'Retirer mon accord ?',
      message: allow
          ? 'Si vous partagez votre position, vous autorisez sa diffusion jusqu’au $end. Cette action ne lance aucun partage.'
          : 'Votre autorisation de partage reviendra à la fin initiale du $end. Si cette heure est passée, la diffusion prendra fin.',
      confirmLabel: allow ? 'Autoriser' : 'Retirer mon accord',
    );
    if (decision == true && context.mounted) {
      await save({
        'action': 'allowExtra',
        'expectedFinish': finish,
        'value': allow,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = data.group;
    final finish = data.finish,
        initial = data.originalFinish,
        permission = data.sharingUntil;
    if (finish == null || initial == null || permission == null) {
      return ListView(
        children: const [Text('Horaires indisponibles. Actualisez la sortie.')],
      );
    }
    final added = Duration(milliseconds: finish - initial).inMinutes;
    final live = group.live && finish > group.now;
    final manage = live && group.me.organizer;
    final theme = Theme.of(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(14),
      children: [
        EventPanel(
          highlighted: true,
          child: Column(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const EventSectionTitle('Fin prévue'),
              Text(finishTime(finish), style: theme.textTheme.titleLarge),
              Text('Départ · ${finishTime(group.start)}'),
              if (added > 0) ...[
                Text('Fin initiale · ${finishTime(initial)}'),
                Text('Prolongation · $added min'),
              ] else
                const Text('Sans horaire de fin, la sortie dure 4 h.'),
              if (manage) ...[
                const Divider(),
                Text(
                  added >= 180
                      ? 'La durée maximale de prolongation est atteinte.'
                      : 'Les inscrits seront prévenus. Vous pouvez ajouter jusqu’à ${180 - added} min au total à partir de maintenant.',
                ),
                for (final m in [30, 60])
                  if (added + m <= 180)
                    OutlinedButton.icon(
                      onPressed: () => _extend(context, finish, m),
                      icon: const Icon(Icons.more_time_rounded),
                      label: Text('Ajouter $m min'),
                    ),
              ] else if (!group.live && group.me.organizer)
                const Text(
                  'Vous pourrez prolonger la sortie pendant le trajet, avant la fin prévue.',
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        EventPanel(
          child: Column(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const EventSectionTitle('Mon partage GPS'),
              Text(
                'Autorisé au plus tard jusqu’au ${finishTime(permission)}.',
                style: theme.textTheme.titleSmall,
              ),
              const Text(
                'Une prolongation de la sortie ne prolonge pas votre autorisation. Votre accord ne démarre aucun partage.',
              ),
              if (live && permission < finish)
                FilledButton(
                  onPressed: () => _agree(context, finish, initial, true),
                  child: const Text('Prolonger mon autorisation GPS'),
                ),
              if (live && permission > initial)
                OutlinedButton(
                  onPressed: () => _agree(context, finish, initial, false),
                  child: const Text('Retirer mon accord'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
