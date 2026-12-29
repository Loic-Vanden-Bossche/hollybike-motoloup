import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:material_ui/material_ui.dart';

import '../widgets/event_workspace.dart';
import 'board_editor.dart';
import 'board_messages.dart';
import 'coordination.dart';
import 'coordination_api.dart';
import 'coordination_page.dart';
import 'group_plans.dart';
import 'group_finish.dart';
import 'incidents.dart';
import 'outing_board.dart';
import 'ride_group.dart';
import 'roll_call.dart';

enum BoardTool {
  messages('Messages de la sortie'),
  assistance('Incidents et assistance'),
  plans('Plan B collectif'),
  finish('Fin de la sortie'),
  rollCall('Appel au regroupement');

  final String title;
  const BoardTool(this.title);
}

class BoardPage extends StatefulWidget {
  final BoardRequest request;
  final BoardTool tool;
  final OutingBoardApi? planApi;
  final String? draftKey;
  const BoardPage({
    super.key,
    required this.request,
    this.tool = BoardTool.messages,
    this.planApi,
    this.draftKey,
  });

  static Future<void> open(
    BuildContext context,
    RideGroupApi group,
    int self, {
    BoardTool tool = BoardTool.messages,
  }) async {
    final auth = context.read<AuthBloc>();
    final session = group.session;
    if (session == null || auth.state.authSession?.key != session) return;
    final api = OutingBoardApi(group.client, session, group.eventId, self);
    final origin = ModalRoute.of(context);
    final nav = Navigator.of(context);
    try {
      await nav.push<void>(
        MaterialPageRoute(
          builder: (_) => BlocListener<AuthBloc, AuthState>(
            bloc: auth,
            listenWhen: (_, state) => state.authSession?.key != session,
            listener: (_, _) {
              if (origin?.isActive == true) nav.popUntil((r) => r == origin);
            },
            child: BoardPage(
              request: api.call,
              planApi: api,
              tool: tool,
              draftKey: 'roll.${accountFolder(session)}.$self.${group.eventId}',
            ),
          ),
        ),
      );
    } finally {
      api.close();
    }
  }

  @override
  State<BoardPage> createState() => _BoardPageState();
}

class _BoardPageState extends State<BoardPage> with WidgetsBindingObserver {
  OutingBoard? _data;
  String? _pending;
  String? _error;
  bool _saving = false, _reading = false;
  int _revision = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resume();
  }

  void _resume() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (_data != null && ModalRoute.isCurrentOf(context) == true) _refresh();
    });
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume();
    } else {
      _timer?.cancel();
      if (widget.tool == BoardTool.assistance) {
        setState(() => _data = null);
      }
      if (_reading) {
        _revision++;
        _reading = false;
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_saving || _reading) return;
    _reading = true;
    await _load(null);
  }

  Future<String?> _save(BoardData change) async {
    if (_saving || _data == null) return 'Actualisez la sortie.';
    setState(() => _saving = true);
    return _load(change);
  }

  Future<void> _pendingRequests(OutingBoardApi api, int revision) async {
    try {
      final day = await CoordinationApi(api).read();
      if (!mounted || revision != _revision) return;
      final mine = day.requests.where((r) => r.pending.contains(api.self));
      setState(
        () => _pending = mine.isEmpty
            ? null
            : mine.any((r) => r.kind == 'relay')
            ? 'Accepter la relève'
            : 'Vérifier le transfert',
      );
    } catch (_) {
      if (mounted && revision == _revision) setState(() => _pending = null);
    }
  }

  Future<String?> _load(BoardData? change) async {
    // A read started before a write must never restore the previous version.
    final revision = ++_revision;
    _reading = change == null;
    String? error;
    bool refresh = false;
    try {
      final result = await widget.request(change);
      if (!mounted || revision != _revision) return null;
      _data = result;
      if (widget.tool == BoardTool.messages &&
          widget.planApi != null &&
          result.group.live) {
        unawaited(_pendingRequests(widget.planApi!, revision));
      } else {
        _pending = null;
      }
    } catch (e) {
      if (!mounted || revision != _revision) return null;
      final status = e is DioException ? e.response?.statusCode : null;
      if (e is GroupSessionChanged || const {401, 403, 404}.contains(status)) {
        _data = null;
        error = 'Accès indisponible. Vérifiez le compte et l’inscription à la sortie.';
      } else if (status == 409) {
        refresh = change != null;
        error = change?['action'] == 'remind'
            ? 'Annonce modifiée ou rappel déjà envoyé dans les 15 dernières minutes.'
            : 'La sortie a changé. Vérifiez la dernière version avant de réessayer.';
      } else if (status == 400) {
        error = 'Vérifiez votre saisie et les droits de modification.';
      } else {
        error = change == null
            ? 'Actualisation impossible. Vérifiez votre connexion.'
            : 'Envoi non confirmé. Vérifiez la connexion et actualisez la sortie.';
      }
    }
    setState(() {
      _saving = _reading = false;
      _error = error;
    });
    if (change != null && ModalRoute.isCurrentOf(context) == true) {
      final message =
          error ?? (change['action'] == 'remind' ? 'Rappel envoyé' : null);
      if (message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    }
    if (refresh) unawaited(_refresh());
    return error;
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final library = context.read<OfflineLibrary?>();
    return EventWorkspace(
      title: widget.tool.title,
      actions: [
        if (widget.tool == BoardTool.plans && library != null)
          IconButton(
            tooltip: 'Sorties hors connexion',
            onPressed: () => openOffline(context, library),
            icon: const Icon(Icons.download_for_offline_outlined),
          ),
        IconButton(
          tooltip: 'Actualiser',
          onPressed: _saving ? null : _refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_saving || data == null && _error == null)
            const LinearProgressIndicator(),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (data != null && _pending != null && widget.planApi != null)
            ListTile(
              leading: const Icon(Icons.handshake_outlined),
              title: Text(_pending!),
              subtitle: const Text('Ouvrir la demande du groupe'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                await CoordinationPage.open(
                  context,
                  widget.planApi!.event,
                  data.group.self,
                  initial: DayTab.requests,
                );
                if (mounted) await _refresh();
              },
            ),
          if (data != null)
            Expanded(
              child: AbsorbPointer(
                absorbing: _saving,
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: switch (widget.tool) {
                    BoardTool.messages => BoardMessages(
                      data: data,
                      save: _save,
                    ),
                    BoardTool.rollCall => RollCallView(
                      data: data,
                      save: _save,
                      draftKey: widget.draftKey,
                    ),
                    BoardTool.assistance => IncidentsView(
                      data: data,
                      save: _save,
                      online: _error == null,
                    ),
                    BoardTool.plans => GroupPlans(
                      data: data,
                      save: _save,
                      api: widget.planApi!,
                      refresh: _refresh,
                    ),
                    BoardTool.finish => GroupFinish(data: data, save: _save),
                  },
                ),
              ),
            ),
        ],
      ),
      bottomBar: data == null || widget.tool != BoardTool.messages
          ? null
          : FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () => composePost(context, data.group, _save),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Écrire un message'),
            ),
    );
  }
}
