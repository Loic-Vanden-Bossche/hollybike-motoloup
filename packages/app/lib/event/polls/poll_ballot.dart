import 'dart:async';

import 'package:dio/dio.dart';
import 'package:hollybike/event/types/euros.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/event_workspace.dart';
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
  final _scroll = ScrollController();
  late final _budget = TextEditingController(
    text: editableEuros(poll.mine?['maxCost']),
  );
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
    _budget.dispose();
    _scroll.dispose();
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
      if (mounted) {
        setState(() => busy = false);
        if (error != null && _scroll.hasClients) _scroll.jumpTo(0);
      }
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
        if (_scroll.hasClients) _scroll.jumpTo(0);
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      PopScope(canPop: !busy, child: _screen(context));

  Widget _screen(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final ceiling = _budget.text;
    final limit = euroCents(ceiling);
    final valid = ceiling.trim().isEmpty || limit != null;
    bool within(PollOption r) => limit == null || r.cost <= limit;
    final accepted = picks.where((id) => within(poll.ride(id))).toList()
      ..sort();
    final ready = !stale && (unavailable || valid && accepted.isNotEmpty);
    final futureDates = poll.dates.indexed
        .where((entry) => entry.$2.start.millisecondsSinceEpoch > poll.now)
        .toList();
    final excluded = picks.length - accepted.length;
    final status = switch ((unavailable, valid, excluded)) {
      (true, _, _) => 'Indisponible',
      (_, false, _) => 'Plafond à corriger',
      (_, _, > 0) =>
        '${countLabel(accepted.length, "choix retenu")} · ${countLabel(excluded, "écarté")}',
      _ => countLabel(accepted.length, 'choix retenu'),
    };
    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (!stale)
          Semantics(
            liveRegion: true,
            child: Text(
              status,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                color: !unavailable && !valid ? c.error : c.secondary,
              ),
            ),
          ),
        if (busy)
          const LinearProgressIndicator()
        else if (stale)
          FilledButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text(
              'Actualiser le sondage',
              textAlign: TextAlign.center,
            ),
          )
        else
          FilledButton.icon(
            onPressed: ready ? () => _submit(accepted, limit) : null,
            icon: const Icon(Icons.check_rounded),
            label: const Text(
              'Enregistrer mon vote',
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
    // In landscape or with the keyboard open the form needs the whole viewport.
    final pin =
        MediaQuery.sizeOf(context).height >= 510 &&
        MediaQuery.viewInsetsOf(context).bottom == 0;
    return EventWorkspace(
      title: 'Mon vote',
      actions: [
        IconButton(
          onPressed: busy ? null : _refresh,
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Actualiser les dates',
        ),
      ],
      bottomBar: poll.open && pin ? footer : null,
      body: !poll.open
          ? const Center(child: Text('Ce sondage est clos.'))
          : AbsorbPointer(
              absorbing: busy,
              child: ListView(
                controller: _scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(error!, style: TextStyle(color: c.error)),
                      ),
                    ),
                  Text(poll.title, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(
                    futureDates.isEmpty
                        ? 'Toutes les dates proposées sont passées.'
                        : 'Cochez les dates possibles pour chaque destination. Ce vote ne vaut pas inscription.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: c.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 16),
                  EventPanel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        RideSwitch(
                          value: unavailable,
                          title: const Text('Aucune disponibilité'),
                          onChanged: (v) => setState(() => unavailable = v),
                        ),
                        if (!unavailable && futureDates.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                            child: TextFormField(
                              controller: _budget,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) => setState(() {}),
                              decoration:
                                  buildGlassInputDecoration(
                                    context,
                                    labelText: 'Mon plafond (€)',
                                    suffixIcon: ceiling.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: 'Effacer mon plafond',
                                            icon: const Icon(
                                              Icons.close_rounded,
                                            ),
                                            onPressed: () {
                                              setState(_budget.clear);
                                            },
                                          ),
                                  ).copyWith(
                                    helperText: 'Facultatif et privé. Les options plus chères par personne sont écartées.',
                                    helperMaxLines: 8,
                                    errorText: valid
                                        ? null
                                        : 'Saisissez un montant comme 25,50 €.',
                                  ),
                            ),
                          ),
                          RideSwitch(
                            value: passenger,
                            title: const Text('Je viens avec un passager'),
                            subtitle: const Text(
                              'À activer seulement si cette personne ne vote pas.',
                            ),
                            onChanged: (v) => setState(() => passenger = v),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!unavailable && futureDates.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const EventSectionTitle('Mes disponibilités'),
                    for (final (i, option) in poll.rides.indexed)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: EventPanel(
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  14,
                                  16,
                                  10,
                                ),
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
                                      style: TextStyle(
                                        color: c.onPrimaryContainer,
                                      ),
                                    ),
                                    if (!within(option))
                                      Text(
                                        'Au-dessus de mon plafond',
                                        style: TextStyle(color: c.tertiary),
                                      ),
                                  ],
                                ),
                              ),
                              if (within(option))
                                for (final (j, day) in futureDates)
                                  _choice(i * poll.dates.length + j, day.label),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    EventPanel(
                      padding: EdgeInsets.zero,
                      child: RideSwitch(
                        title: const Text(
                          'Préviens-moi si ce choix est retenu',
                        ),
                        subtitle: const Text(
                          'Une alerte à la publication pour l’un de mes choix. Je déciderai ensuite de m’inscrire.',
                        ),
                        value: notify,
                        onChanged: accepted.isEmpty
                            ? null
                            : (value) => setState(() => notify = value),
                      ),
                    ),
                  ],
                  if (!pin) ...[const SizedBox(height: 16), footer],
                ],
              ),
            ),
    );
  }

  Widget _choice(int id, String label) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final selected = picks.contains(id);
    return CheckboxListTile(
      key: ValueKey("poll-choice-$id"),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      controlAffinity: ListTileControlAffinity.leading,
      value: selected,
      selected: selected,
      selectedTileColor: c.secondary.withValues(alpha: .10),
      activeColor: c.secondary,
      checkColor: c.onSecondary,
      title: Text(
        label,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: selected ? c.secondary : c.onPrimary,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      onChanged: (v) => setState(() {
        if (v!) {
          picks.add(id);
        } else {
          picks.remove(id);
        }
      }),
    );
  }
}
