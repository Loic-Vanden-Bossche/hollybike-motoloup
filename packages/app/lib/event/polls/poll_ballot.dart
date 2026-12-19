import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:material_ui/material_ui.dart';

import 'ride_poll.dart';

class PollBallot extends StatefulWidget {
  final RidePoll poll;
  final PollRequest request;
  const PollBallot({super.key, required this.poll, required this.request});
  @override
  State<PollBallot> createState() => _PollBallotState();
}

class _PollBallotState extends State<PollBallot> {
  RidePoll get poll => widget.poll;
  late final picks = poll.choices;
  late String ceiling = pollEuros(poll.mine?['maxCost']);
  late bool passenger = poll.mine?['passenger'] == true;
  late bool unavailable =
      poll.mine != null && (poll.mine!['picks'] as List).isEmpty;
  bool busy = false;
  String? error;

  Future<void> _submit(List<int> accepted, int? amount) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await widget.request(poll.id, {
        'action': 'vote',
        'answer': {
          'picks': unavailable ? <int>[] : accepted,
          if (!unavailable && amount != null) 'maxCost': amount,
          'passenger': !unavailable && passenger,
        },
      });
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context, saved);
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
    final theme = Theme.of(context), c = theme.colorScheme;
    final limit = pollCents(ceiling);
    final valid = ceiling.trim().isEmpty || limit != null;
    bool within(PollOption r) => limit == null || r.cost <= limit;
    final accepted = picks.where((id) => within(poll.ride(id))).toList()
      ..sort();
    final ready = unavailable || valid && accepted.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const FittedBox(child: Text('Mes disponibilités'))),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text(poll.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              const Text(
                'Cochez les dates qui vous conviennent pour chaque sortie. Ce vote ne vaut pas inscription.',
              ),
              const SizedBox(height: 16),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: unavailable,
                title: const Text('Aucune disponibilité'),
                onChanged: (v) => setState(() => unavailable = v!),
              ),
              if (!unavailable) ...[
                TextFormField(
                  initialValue: ceiling,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (v) => setState(() => ceiling = v),
                  decoration: buildGlassInputDecoration(
                    context,
                    labelText: 'Mon plafond (€)',
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  valid
                      ? 'Par personne, facultatif et privé. Les options plus chères sont exclues.'
                      : 'Saisissez un montant comme 25,50 €.',
                  style: TextStyle(
                    color: valid ? c.onPrimaryContainer : c.error,
                    fontSize: 13,
                  ),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: passenger,
                  title: const Text('Je viens avec un passager'),
                  subtitle: const Text(
                    'À cocher seulement si cette personne ne vote pas.',
                  ),
                  onChanged: (v) => setState(() => passenger = v),
                ),
                for (final (i, option) in poll.rides.indexed)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Material(
                      color: c.primaryContainer,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: c.outlineVariant.withValues(alpha: .28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Text(
                                  option.destination,
                                  style: theme.textTheme.titleMedium,
                                ),
                                Text(
                                  option.caption,
                                  style: TextStyle(color: c.onPrimaryContainer),
                                ),
                              ],
                            ),
                          ),
                          if (!within(option))
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                              child: Text(
                                'Au-dessus de mon plafond',
                                style: TextStyle(color: c.error),
                              ),
                            )
                          else
                            for (final (j, day) in poll.dates.indexed)
                              if (day.start.millisecondsSinceEpoch > poll.now)
                                _choice(i * poll.dates.length + j, day.label),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                Text(
                  countLabel(accepted.length, 'choix retenu'),
                  style: TextStyle(
                    color: c.secondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (error != null) Text(error!, style: TextStyle(color: c.error)),
              if (busy)
                const LinearProgressIndicator()
              else
                FilledButton(
                  onPressed: ready ? () => _submit(accepted, limit) : null,
                  child: const Text(
                    'Enregistrer ma réponse',
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choice(int id, String label) => CheckboxListTile(
    controlAffinity: ListTileControlAffinity.leading,
    value: picks.contains(id),
    activeColor: Theme.of(context).colorScheme.secondary,
    title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
    onChanged: (v) => setState(() {
      if (v!) {
        picks.add(id);
      } else {
        picks.remove(id);
      }
    }),
  );
}
