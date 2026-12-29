import 'dart:async';

import 'package:dio/dio.dart';
import 'package:hollybike/event/types/euros.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:material_ui/material_ui.dart';

import 'ride_poll.dart';

class PollBallot extends StatefulWidget {
  final RidePoll poll;
  final PollRequest request;
  final ValueChanged<RidePoll>? onRefreshed;
  const PollBallot({
    super.key,
    required this.poll,
    required this.request,
    this.onRefreshed,
  });
  @override
  State<PollBallot> createState() => _PollBallotState();
}

class _PollBallotState extends State<PollBallot> with WidgetsBindingObserver {
  late RidePoll poll = widget.poll;
  late final picks = poll.choices;
  late String ceiling = editableEuros(poll.mine?['maxCost']);
  late bool passenger = poll.mine?['passenger'] == true;
  late bool unavailable =
      poll.mine != null && (poll.mine!['picks'] as List).isEmpty;
  late bool notify = poll.notify;
  bool busy = false;
  bool stale = false;
  Timer? _expiration;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watchDates();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiration?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) _refresh();
  }

  void _watchDates() {
    _expiration?.cancel();
    final starts =
        poll.dates
            .map((date) => date.start.millisecondsSinceEpoch)
            .where((time) => time > poll.now)
            .toList()
          ..sort();
    if (poll.open && starts.isNotEmpty) {
      _expiration = Timer(Duration(milliseconds: starts.first - poll.now), () {
        if (!busy) _refresh();
      });
    }
  }

  Future<void> _refresh() async {
    if (busy) return;
    setState(() {
      busy = true;
      stale = true;
      error = null;
    });
    try {
      final latest = await widget.request(poll.id);
      if (!mounted) return;
      // Do not transfer a selection to a different ride if indices changed.
      final retained = <int>{};
      final removed = <String>[];
      for (final id in picks) {
        final date = poll.date(id), ride = poll.ride(id);
        final day = latest.dates.indexWhere(
          (d) =>
              d.start == date.start &&
              d.finish == date.finish &&
              d.start.millisecondsSinceEpoch > latest.now,
        );
        final destination = latest.rides.indexWhere(
          (r) =>
              r.destination == ride.destination &&
              r.level == ride.level &&
              r.cost == ride.cost,
        );
        if (day < 0 || destination < 0) {
          removed.add('${ride.destination} · ${date.label}');
        } else {
          retained.add(destination * latest.dates.length + day);
        }
      }
      setState(() {
        picks
          ..clear()
          ..addAll(retained);
        poll = latest;
        stale = false;
        if (removed.isNotEmpty) {
          error =
              'Choix indisponibles, vérifiez votre réponse.\n${removed.join('\n')}';
        }
      });
      widget.onRefreshed?.call(latest);
      _watchDates();
    } catch (e) {
      if (mounted) setState(() => error = pollError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _submit(List<int> accepted, int? amount) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await widget.request(poll.id, {
        'action': 'vote',
        'notify': !unavailable && notify,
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
      if (mounted && e is DioException && e.response?.statusCode == 409) {
        busy = false;
        await _refresh();
        return;
      }
      if (mounted) {
        setState(() {
          busy = false;
          error = pollError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      PopScope(canPop: !busy, child: _screen(context));

  Widget _screen(BuildContext context) {
    final bar = AppBar(
      title: const FittedBox(child: Text('Mon vote')),
      actions: [
        IconButton(
          onPressed: busy ? null : _refresh,
          icon: const Icon(Icons.refresh),
          tooltip: 'Actualiser les dates',
        ),
      ],
    );
    if (!poll.open) {
      return Scaffold(
        appBar: bar,
        body: const Center(child: Text('Ce sondage est clos.')),
      );
    }
    final theme = Theme.of(context), c = theme.colorScheme;
    final limit = euroCents(ceiling);
    final valid = ceiling.trim().isEmpty || limit != null;
    bool within(PollOption r) => limit == null || r.cost <= limit;
    final accepted = picks.where((id) => within(poll.ride(id))).toList()
      ..sort();
    final ready = !stale && (unavailable || valid && accepted.isNotEmpty);
    return Scaffold(
      appBar: bar,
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
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Préviens-moi si ce choix est retenu'),
                  subtitle: const Text(
                    'Une alerte à la publication pour l’un de mes choix. Je déciderai ensuite de m’inscrire.',
                  ),
                  value: notify,
                  onChanged: accepted.isEmpty
                      ? null
                      : (value) => setState(() => notify = value),
                ),
              ],
              const SizedBox(height: 12),
              if (error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(error!, style: TextStyle(color: c.error)),
                ),
              if (busy)
                const LinearProgressIndicator()
              else if (stale)
                FilledButton(
                  onPressed: _refresh,
                  child: const Text('Actualiser le sondage'),
                )
              else
                FilledButton(
                  onPressed: ready ? () => _submit(accepted, limit) : null,
                  child: const Text(
                    'Enregistrer mon vote',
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
    key: ValueKey("poll-choice-$id"),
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
