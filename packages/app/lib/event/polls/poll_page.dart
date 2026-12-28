import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:material_ui/material_ui.dart';

import '../bloc/events_bloc/events_event.dart';
import '../bloc/events_bloc/future_events_bloc.dart';
import '../bloc/events_bloc/user_events_bloc.dart';
import '../services/event/event_repository.dart';
import 'poll_detail.dart';
import 'poll_forms.dart';
import 'ride_poll.dart';

class PollEntry extends StatelessWidget {
  const PollEntry({super.key});

  static Future<void> open(
    BuildContext context, {
    PollProposal? proposal,
    int? pollId,
    bool Function()? stillRequested,
  }) async {
    final origin = ModalRoute.of(context);
    final nav = Navigator.of(context);
    final auth = context.read<AuthBloc>();
    final session = auth.state.authSession?.key;
    if (session == null) return;
    final service = PollApi(context.read<DioClient>(), session);
    final repository = context.read<EventRepository>();
    final router = context.router;
    final future = context.read<FutureEventsBloc?>();
    final mine = context.read<UserEventsBloc?>();
    bool active() =>
        nav.mounted &&
        auth.state.authSession?.key == session &&
        origin?.isActive == true;

    Future<void> openDraft(int id) async {
      final details = await repository.fetchEventDetails(id);
      if (!active()) return;
      nav.popUntil((r) => r == origin);
      if (future != null && !future.isClosed) future.add(RefreshEvents());
      if (mine != null && !mine.isClosed) mine.add(RefreshEvents());
      router.push(
        EventDetailsRoute(
          event: details.event.toMinimalEvent(),
          animate: false,
        ),
      );
    }

    Future<T?> push<T>(Widget page) => nav.push<T>(
      MaterialPageRoute<T>(
        builder: (_) => BlocListener<AuthBloc, AuthState>(
          bloc: auth,
          listenWhen: (_, s) => s.authSession?.key != session,
          listener: (_, _) {
            if (origin?.isActive == true) nav.popUntil((r) => r == origin);
          },
          child: page,
        ),
      ),
    );

    try {
      if (pollId != null) {
        final poll = await service.poll(pollId);
        if (active() &&
            origin?.isCurrent == true &&
            poll.id == pollId &&
            (stillRequested?.call() ?? true)) {
          await push<void>(
            PollDetail(
              initial: poll,
              request: service.poll,
              openDraft: openDraft,
            ),
          );
        }
        return;
      }
      if (proposal == null) {
        await push<void>(
          PollPage(
            load: service.list,
            create: service.create,
            request: service.poll,
            openDraft: openDraft,
          ),
        );
        return;
      }

      // Keep the outing form intact on back. Only a successful poll replaces it.
      final created = await push<RidePoll>(
        PollEditor(
          create: service.create,
          title: proposal.title,
          note: proposal.note,
          initialSlot: proposal.slot,
        ),
      );
      if (created == null || !active()) return;
      nav.popUntil((r) => r == origin);
      await push<void>(
        PollDetail(
          initial: created,
          request: service.poll,
          openDraft: openDraft,
        ),
      );
    } finally {
      service.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = context.read<DioClient?>();
    if (client == null) return const SizedBox.shrink();
    final session = context.select(
      (AuthBloc bloc) => bloc.state.authSession?.key,
    );
    if (session == null) return const SizedBox.shrink();
    return _ClubEntry(key: ValueKey(session), client: client, session: session);
  }
}

class _ClubEntry extends StatefulWidget {
  final DioClient client;
  final SessionKey session;
  const _ClubEntry({super.key, required this.client, required this.session});
  @override
  State<_ClubEntry> createState() => _ClubEntryState();
}

class _ClubEntryState extends State<_ClubEntry> {
  late final api = PollApi(widget.client, widget.session);
  Future<List<PollData>>? summary;
  bool visible = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final show =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (!visible && show) summary = api.list();
    visible = show;
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return FutureBuilder<List<PollData>>(
      future: summary,
      builder: (_, state) {
        final pending =
            state.data
                ?.where((p) => p['open'] == true && p['answered'] != true)
                .length ??
            0;
        return RideAction(
          onTap: () => PollEntry.open(context),
          icon: Icons.how_to_vote_outlined,
          label: 'Sondages du club',
          detail: ContentReveal(
            ready: pending > 0,
            revision: pending,
            resize: true,
            alignment: Alignment.centerLeft,
            child: pending > 0
                ? Text(
                    '$pending en attente de réponse',
                    style: TextStyle(color: c.secondary),
                  )
                : const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}

class PollPage extends StatefulWidget {
  final Future<List<PollData>> Function() load;
  final Future<RidePoll> Function(PollData) create;
  final PollRequest request;
  final OpenDraft openDraft;
  const PollPage({
    super.key,
    required this.load,
    required this.create,
    required this.request,
    required this.openDraft,
  });
  @override
  State<PollPage> createState() => _PollPageState();
}

class _PollPageState extends State<PollPage> {
  late Future<List<PollData>> polls = widget.load();
  bool busy = false;
  String? error;

  void _refresh() => setState(() {
    error = null;
    polls = widget.load();
  });

  Future<void> _show([int? id]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final poll = id == null
          ? await Navigator.of(context).push(
              MaterialPageRoute<RidePoll>(
                builder: (_) => PollEditor(create: widget.create),
              ),
            )
          : await widget.request(id);
      if (!mounted || poll == null || ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PollDetail(
            initial: poll,
            request: widget.request,
            openDraft: widget.openDraft,
          ),
        ),
      );
      if (mounted && ModalRoute.isCurrentOf(context) == true) _refresh();
    } catch (e) {
      if (mounted) setState(() => error = pollError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(child: Text('Sondages du club')),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: busy ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<PollData>>(
          future: polls,
          builder: (_, state) {
            final rows = state.data ?? [];
            final active = rows.where((p) => p['open'] == true);
            final closed = rows.where((p) => p['open'] != true);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Text(
                  'Préparons la prochaine sortie',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Comparez les dates et les destinations avant de créer une sortie.',
                  style: TextStyle(color: c.onPrimaryContainer),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: busy ? null : () => _show(),
                  icon: const Icon(Icons.add),
                  label: const Text(
                    'Nouveau sondage',
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 18),
                if (busy || state.connectionState != ConnectionState.done)
                  const LinearProgressIndicator(),
                if (error != null || state.hasError)
                  Text(
                    error ?? pollError(state.error!),
                    style: TextStyle(color: c.error),
                  ),
                if (state.hasError)
                  TextButton(
                    onPressed: _refresh,
                    child: const Text('Réessayer'),
                  ),
                if (state.hasData && active.isEmpty)
                  const Text('Aucun sondage en cours.'),
                for (final row in active) _tile(row),
                if (closed.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text('Terminés', style: theme.textTheme.titleMedium),
                  for (final row in closed) _tile(row),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _tile(PollData row) {
    final c = Theme.of(context).colorScheme;
    final label = row['open'] == true
        ? (row['answered'] == true ? 'Répondu' : 'À vous de voter')
        : (row['converted'] == true ? 'Choix retenu' : 'Terminé');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          onTap: busy ? null : () => _show(row['id']),
          title: Text(
            row['title'],
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${row["author"]} · ${countLabel(row["dates"], "date")} · ${countLabel(row["rides"], "destination")}',
              ),
              Text(
                label,
                style: TextStyle(
                  color: c.secondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
      ),
    );
  }
}
