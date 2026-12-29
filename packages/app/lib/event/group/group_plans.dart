import 'package:hollybike/offline/meeting_code.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/event_workspace.dart';
import 'outing_board.dart';
import 'signal_sheet.dart';

class GroupPlans extends StatefulWidget {
  final OutingBoard data;
  final BoardSave save;
  final OutingBoardApi api;
  final Future<void> Function() refresh;
  const GroupPlans({
    super.key,
    required this.data,
    required this.save,
    required this.api,
    required this.refresh,
  });

  @override
  State<GroupPlans> createState() => _GroupPlansState();
}

class _GroupPlansState extends State<GroupPlans> {
  int? _busy;
  String? _notice;

  bool _current(GroupPlan plan) =>
      mounted &&
      widget.data.plans.any(
        (p) =>
            p.step == plan.step &&
            p.version == plan.version &&
            p.state == plan.state,
      );

  Future<void> _track(
    GroupPlan plan,
    String title, {
    bool download = false,
  }) async {
    if (_busy != null) return;
    if (!download &&
        (!await confirmGroupStop(
              context,
              'Guider sur la version ${plan.version} ?',
            ) ||
            !_current(plan))) {
      return;
    }
    setState(() {
      _busy = plan.step;
      _notice = null;
    });
    final api = widget.api;
    try {
      final raw = await api.track(plan);
      if (!_current(plan)) return;
      if (download) {
        final store = await api.plans();
        if (!_current(plan)) return;
        await store.save(api.event, plan, title, raw);
        if (!mounted) return;
        await store.reconcile(api.event, widget.data.plans);
        if (!_current(plan)) return;
        _notice =
            'Tracé de la version ${plan.version} enregistré dans « Sorties hors connexion ».';
      } else if (mounted) {
        final latest = await api();
        if (!mounted || !_current(plan)) return;
        if (!latest.plans.any(
          (p) =>
              p.published &&
              p.step == plan.step &&
              p.version == plan.version &&
              p.confirmed.contains(api.self),
        )) {
          _notice = 'Le plan B a changé. Vérifiez la nouvelle version.';
          await widget.refresh();
          return;
        }
        await openGuidance(
          context,
          title: 'Plan B · $title',
          eventId: api.event,
          branchMember: api.self,
          activity: plan.activity,
          stepId: plan.step,
          variant: true,
          track: Future.value(raw),
        );
      }
    } catch (_) {
      if (!mounted) return;
      _notice =
          'Tracé indisponible. Vérifiez la connexion et la version du plan B.';
      await widget.refresh();
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  String _comparison(GroupPlan p) {
    final km = (p.extraMeters.abs() / 1000)
        .toStringAsFixed(1)
        .replaceFirst('.', ',');
    final minutes = (p.extraSeconds.abs() / 60).round();
    String sign(int amount) => amount < 0
        ? '−'
        : amount > 0
        ? '+'
        : '';
    return '${sign(p.extraMeters)}$km km · ${sign(p.extraSeconds)}$minutes min · ${p.pauses} pause${p.pauses > 1 ? 's' : ''}';
  }

  Widget _card(GroupPlan p) {
    final group = widget.data.group;
    final me = group.me;
    final title = widget.data.steps[p.step] ?? 'Étape ${p.step}';
    final missing = group.members.where((m) => !p.confirmed.contains(m.id));
    final confirmed = p.confirmed.contains(group.self);
    final theme = Theme.of(context);
    Widget action(String name, String label, {bool secondary = false}) {
      Future<void> run() async {
        if (await confirmGroupStop(context, '$label ?') && _current(p)) {
          await widget.save(p.change(name));
        }
      }

      return secondary
          ? OutlinedButton(onPressed: run, child: Text(label))
          : FilledButton(onPressed: run, child: Text(label));
    }

    return EventPanel(
      highlighted: p.published,
      child: Column(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EventSectionTitle(
            'Version ${p.version} · ${p.withdrawn
                ? 'Retirée'
                : p.published
                ? 'Publiée'
                : 'En préparation'}',
          ),
          Text(title, style: theme.textTheme.titleLarge),
          if (!p.withdrawn) ...[
            Text(_comparison(p), style: theme.textTheme.titleSmall),
            Text(
              'Écarts par rapport au tracé initial et nombre de pauses de la variante.',
              style: theme.textTheme.bodySmall,
            ),
            Row(
              spacing: 10,
              children: [
                Icon(
                  Icons.pin_drop_outlined,
                  color: theme.colorScheme.secondary,
                ),
                Expanded(child: Text('Regroupement · ${p.meeting}')),
              ],
            ),
            if (p.published) ...[
              const Divider(height: 1),
              Text(
                'Version confirmée · ${group.members.length - missing.length} sur ${group.members.length}',
              ),
              if (missing.isNotEmpty)
                Text(
                  'En attente · ${missing.map((m) => m.name).join(', ')}',
                  style: theme.textTheme.bodySmall,
                ),
              if (!confirmed)
                action('confirmPlan', 'Confirmer la version ${p.version}')
              else ...[
                const Text('Vous avez confirmé cette version.'),
                FilledButton.icon(
                  onPressed: () => _track(p, title),
                  icon: const Icon(Icons.navigation_outlined),
                  label: const Text('Guider sur le plan B'),
                ),
              ],
            ] else if (me.organizer)
              action('publishPlan', 'Publier la version ${p.version}'),
            if (_busy == p.step) const LinearProgressIndicator(),
            OutlinedButton.icon(
              onPressed: () => _track(p, title, download: true),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Télécharger le plan B'),
            ),
            if (me.organizer)
              action(
                'withdrawPlan',
                'Retirer la version ${p.version}',
                secondary: true,
              ),
          ] else
            const Text(
              'Cette variante a été retirée. Le tracé initial reste disponible.',
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AbsorbPointer(
    absorbing: _busy != null,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'Le plan B ne remplace jamais le tracé initial. À l’arrêt, confirmez votre choix puis lancez le guidage.',
        ),
        if (_notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_notice!),
          ),
        ShareMeeting(
          host: widget.api.session.host,
          event: widget.api.event,
          store: widget.api.plans,
          current: () =>
              mounted &&
              context.read<AuthBloc>().state.authSession?.key ==
                  widget.api.session,
        ),
        if (widget.data.plans.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              widget.data.group.me.organizer
                  ? 'Aucune variante. Dans « État du parcours », utilisez « Chercher une variante » puis préparez le plan B.'
                  : 'Aucune variante préparée pour cette sortie.',
            ),
          ),
        for (final p in widget.data.plans) ...[
          const SizedBox(height: 12),
          _card(p),
        ],
      ],
    ),
  );
}
