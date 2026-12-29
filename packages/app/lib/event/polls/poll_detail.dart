import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/app/holly_link.dart';
import 'package:hollybike/app/share_link.dart';

import '../types/event_summary.dart';
import 'poll_ballot.dart';
import 'ride_poll.dart';

class PollDetail extends StatefulWidget {
  final RidePoll initial;
  final PollRequest request;
  final OpenDraft openDraft;
  const PollDetail({
    super.key,
    required this.initial,
    required this.request,
    required this.openDraft,
  });
  @override
  State<PollDetail> createState() => _PollDetailState();
}

class _PollDetailState extends State<PollDetail> {
  late RidePoll poll = widget.initial;
  bool busy = false;
  String? error;

  Future<void> _act([PollData? change]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.request(poll.id, change);
      if (!mounted) return;
      setState(() => poll = result);
      if (change?['action'] == 'draft' &&
          ModalRoute.isCurrentOf(context) == true) {
        await widget.openDraft(result.event!);
      }
    } catch (e) {
      if (mounted) setState(() => error = pollError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _vote() async {
    final result = await Navigator.push<RidePoll>(
      context,
      MaterialPageRoute(
        builder: (_) => PollBallot(
          poll: poll,
          request: widget.request,
          onRefreshed: (updated) {
            if (mounted) setState(() => poll = updated);
          },
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      poll = result;
      error = null;
    });
  }

  Future<void> _confirm(String action, [PollResult? score]) async {
    final draft = score != null;
    final close = action == 'close';
    final option = draft ? poll.ride(score.id) : null;
    final ok = await showGlassConfirmationDialog(
      context: context,
      title: draft
          ? 'Créer le brouillon ?'
          : close
          ? 'Clore sans sortie ?'
          : 'Retirer ma réponse ?',
      message: draft
          ? [
              option!.destination,
              poll.date(score.id).label,
              option.caption,
              'Budget estimé du groupe · ${formatEventMoney(option.cost * score.people)} pour ${countLabel(score.people, "personne")}.',
              'Le sondage sera clos. Vous pourrez modifier la sortie avant publication. Chaque membre devra ensuite s’inscrire.',
            ].join('\n\n')
          : close
          ? 'Les réponses seront figées. Vous ne pourrez plus créer de sortie à partir de ce sondage.'
          : 'Votre vote et votre plafond seront effacés. Vous pourrez répondre à nouveau.',
      confirmLabel: draft
          ? 'Créer le brouillon'
          : close
          ? 'Clore'
          : 'Retirer',
      destructiveConfirm: !draft,
    );
    if (!mounted || ok != true) return;
    await _act({
      'action': action,
      'revision': poll.revision,
      if (draft) 'selected': score.id,
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final highlight = poll.highlight;
    final rest = poll.scores
        .where((s) => s != highlight && (!poll.open || poll.future(s.id)))
        .toList();
    final answered = poll.mine != null;
    final reply = answered && (poll.mine!['picks'] as List).isEmpty
        ? 'Indisponible'
        : '${countLabel(poll.choices.length, "choix retenu")}${poll.mine?['passenger'] == true ? ' · Avec passager' : ''}';
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(child: Text('Sondage du club')),
        actions: [
          if (canShareLink(context))
            IconButton(
              tooltip: 'Partager le sondage',
              icon: const Icon(Icons.share_outlined),
              onPressed: () => shareLink(
                context,
                Uri.https(HollyLink.site, '/polls/${poll.id}'),
              ),
            ),
          IconButton(
            onPressed: busy ? null : () => _act(),
            tooltip: 'Actualiser les votes',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(error!, style: TextStyle(color: c.error)),
              ),
            Expanded(
              child: AbsorbPointer(
                absorbing: busy,
                child: RefreshIndicator(
                  onRefresh: () => _act(),
                  child: ListView(
                    key: ValueKey(poll.open),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Text(poll.title, style: theme.textTheme.titleLarge),
                      const SizedBox(height: 6),
                      Text(
                        '${poll.author}  ·  ${countLabel(poll.responses, "réponse")}${poll.open ? "" : "  ·  Terminé"}',
                        style: TextStyle(color: c.onPrimaryContainer),
                      ),
                      if (poll.note.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(poll.note),
                      ],
                      if (poll.open) ...[
                        const SizedBox(height: 16),
                        if (answered) ...[
                          Text(
                            'Ma réponse · $reply',
                            style: TextStyle(color: c.secondary),
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (answered)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: _vote,
                            label: const Text(
                              'Modifier ma réponse',
                              textAlign: TextAlign.center,
                            ),
                          )
                        else
                          FilledButton.icon(
                            icon: const Icon(Icons.how_to_vote_outlined),
                            onPressed: _vote,
                            label: const Text(
                              'Donner mes disponibilités',
                              textAlign: TextAlign.center,
                            ),
                          ),
                      ],
                      if (poll.notify)
                        TextButton.icon(
                          onPressed: () => _act({'action': 'unsubscribe'}),
                          icon: const Icon(Icons.notifications_off_outlined),
                          label: const Text(
                            'Désactiver mon alerte',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      if (poll.event != null) ...[
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () async {
                            try {
                              await widget.openDraft(poll.event!);
                            } catch (e) {
                              if (mounted) setState(() => error = pollError(e));
                            }
                          },
                          child: const Text('Ouvrir la sortie'),
                        ),
                      ],
                      const SizedBox(height: 20),
                      if (highlight != null) ...[
                        _score(highlight, true),
                        const SizedBox(height: 18),
                      ] else if (poll.open) ...[
                        Text(
                          'Dès les premiers votes compatibles, la proposition réunissant le plus de personnes apparaîtra ici.',
                          style: TextStyle(color: c.onPrimaryContainer),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (rest.isNotEmpty) ...[
                        Text(
                          highlight == null
                              ? 'Propositions'
                              : 'Autres possibilités',
                          style: theme.textTheme.titleMedium,
                        ),
                        for (final score in rest)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: _score(score, false),
                          ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Le classement inclut les passagers. À égalité, priorité au plus grand nombre de membres, puis au tarif le plus bas et au départ le plus proche.',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (answered)
                        TextButton(
                          onPressed: () => _confirm('withdraw'),
                          child: const Text('Retirer ma réponse'),
                        ),
                      if (poll.manager && poll.open)
                        TextButton(
                          onPressed: () => _confirm('close'),
                          child: const Text('Clore sans créer de sortie'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _score(PollResult score, bool highlight) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final ride = poll.ride(score.id);
    final canPick =
        poll.manager && poll.open && score.people > 0 && poll.future(score.id);
    final accent = highlight ? c.secondary : c.onPrimaryContainer;
    final max = poll.open
        ? poll.highlight?.people ?? 0
        : poll.scores.first.people;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: (highlight ? c.secondary : c.outlineVariant).withValues(
            alpha: .38,
          ),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              c.secondary.withValues(alpha: highlight ? .15 : 0),
              c.primaryContainer,
            ),
            c.primaryContainer,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (highlight)
            Row(
              spacing: 6,
              children: [
                Icon(
                  poll.selected == null
                      ? Icons.auto_awesome_outlined
                      : Icons.check_circle_outline,
                  size: 18,
                  color: accent,
                ),
                Expanded(
                  child: Text(
                    poll.selected == null
                        ? 'Option recommandée'
                        : 'Choix retenu',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          Text(ride.destination, style: theme.textTheme.titleMedium),
          Text(
            poll.date(score.id).label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text(ride.caption, style: TextStyle(color: c.onPrimaryContainer)),
          if (max > 0)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: (score.people / max).clamp(0, 1)),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (_, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 5,
                color: accent,
                backgroundColor: accent.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                countLabel(score.people, 'personne'),
                style: TextStyle(color: accent, fontWeight: FontWeight.w700),
              ),
              if (score.guests > 0)
                Text('dont ${countLabel(score.guests, "passager")}'),
              if (poll.choices.contains(score.id))
                Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: c.secondary,
                  semanticLabel: 'Mon choix',
                ),
            ],
          ),
          if (canPick && highlight && poll.mine != null)
            FilledButton.icon(
              onPressed: () => _confirm('draft', score),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Créer la sortie', textAlign: TextAlign.center),
            )
          else if (canPick)
            OutlinedButton.icon(
              onPressed: () => _confirm('draft', score),
              icon: const Icon(Icons.event_available_outlined),
              label: Text(
                highlight ? 'Créer la sortie' : 'Retenir ce choix',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}
